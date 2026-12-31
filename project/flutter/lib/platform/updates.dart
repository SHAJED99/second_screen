import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Must match the GitHub release tag, without the leading v.
const appVersion = '0.19.2';

const projectUrl = 'https://github.com/SHAJED99/second_screen';
const setupName = 'TabBridge-Setup-Windows-x64.exe';

/// The download page. Its source is project/site, published from gh-pages.
const shareUrl = 'https://shajed99.github.io/second_screen/';

const shareMessage =
    'TabBridge: use your Android phone as a second Windows screen.\n$shareUrl';

/// Opens a web or mail link in the default Windows app.
Future<bool> openLink(String url) async {
  try {
    final result = await Process.run('rundll32.exe', [
      'url.dll,FileProtocolHandler',
      url,
    ]);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

bool isNewer(String candidate, String current) {
  final a = candidate.split('.').map(int.parse).toList();
  final b = current.split('.').map(int.parse).toList();
  for (int i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

enum UpdatePhase { idle, checking, current, available, downloading, installing }

/// Finds, downloads and starts the newest published Windows installer.
class Updates extends ChangeNotifier {
  Updates({
    this.page = '$projectUrl/releases/latest',
    this.files = '$projectUrl/releases/download/',
  });

  /// Redirects to the newest release. Unlike GitHub's API, it has no small
  /// hourly limit that everyone behind one internet address shares.
  final String page, files;

  /// Closes the app so that the installer can continue.
  Future<void> Function()? exitApp;
  UpdatePhase phase = UpdatePhase.idle;
  String latest = '', error = '';
  double progress = 0;
  String _url = '', _hash = '';
  Timer? _timer;
  bool _quiet = false;

  bool get available => latest.isNotEmpty;
  bool get working =>
      phase == UpdatePhase.checking ||
      phase == UpdatePhase.downloading ||
      phase == UpdatePhase.installing;

  void init() {
    // Installers from earlier updates are no longer needed.
    try {
      for (final old in Directory.systemTemp.listSync()) {
        if (old is Directory &&
            RegExp(r'\\tabbridge-update-[0-9a-f]+$').hasMatch(old.path)) {
          _remove(old);
        }
      }
    } on FileSystemException catch (_) {}
    unawaited(check(quiet: true));
    _timer = Timer.periodic(
      const Duration(hours: 12),
      (_) => check(quiet: true),
    );
  }

  void _remove(Directory folder) {
    try {
      final setup = File('${folder.path}\\$setupName');
      if (setup.existsSync()) setup.deleteSync();
      folder.deleteSync(); // Refuses a folder that holds anything else.
    } on FileSystemException catch (_) {} // Still open. The next start retries.
  }

  void _set(UpdatePhase next, [String message = '']) {
    phase = next;
    error = message;
    notifyListeners();
  }

  HttpClient _client() =>
      HttpClient()..connectionTimeout = const Duration(seconds: 15);

  Future<void> check({bool quiet = false}) async {
    // Opening the dialog during an automatic check must still show a failure.
    _quiet = quiet && (_quiet || phase != UpdatePhase.checking);
    if (working) return;
    _set(UpdatePhase.checking);
    final client = _client();
    try {
      await _find(client);
      _set(available ? UpdatePhase.available : UpdatePhase.current);
    } catch (e) {
      final offline = e is SocketException || e is TimeoutException;
      // An automatic check must not disturb someone who is offline.
      _set(
        available ? UpdatePhase.available : UpdatePhase.idle,
        _quiet
            ? ''
            : offline
            ? 'Could not reach GitHub. Check your internet.'
            : 'GitHub could not answer the update check. Try again later.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _find(HttpClient client) async {
    const limit = Duration(seconds: 20);
    final request = await client.getUrl(Uri.parse(page));
    request.followRedirects = false;
    final response = await request.close().timeout(limit);
    final target = response.headers.value('location') ?? '';
    final tag = RegExp(
      r'/releases/tag/v(\d+\.\d+\.\d+)$',
    ).firstMatch(target)?.group(1);
    if (!response.isRedirect || tag == null) {
      throw HttpException('GitHub replied ${response.statusCode}');
    }
    if (!isNewer(tag, appVersion)) {
      latest = '';
      return;
    }
    final sums = await (await client.getUrl(
      Uri.parse('${files}v$tag/SHA256SUMS.txt'),
    )).close().timeout(limit);
    if (sums.statusCode != 200) {
      throw HttpException('GitHub replied ${sums.statusCode}');
    }
    final hash = RegExp(
      '^([0-9a-f]{64}) [ *]${RegExp.escape(setupName)}\\s*\$',
      multiLine: true,
    ).firstMatch(await sums.transform(utf8.decoder).join().timeout(limit));
    if (hash == null) throw const FormatException('No checksum');
    _url = '${files}v$tag/$setupName';
    _hash = hash.group(1)!;
    latest = tag;
  }

  /// Downloads the installer and returns it only if its checksum matches.
  Future<File> download() async {
    final folder = Directory.systemTemp.createTempSync('tabbridge-update-');
    final file = File('${folder.path}\\$setupName');
    final client = _client();
    try {
      final request = await client.getUrl(Uri.parse(_url));
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200) {
        throw HttpException('GitHub replied ${response.statusCode}');
      }
      final out = file.openWrite();
      try {
        int received = 0;
        await out.addStream(
          response.timeout(const Duration(seconds: 30)).map((bytes) {
            received += bytes.length;
            final next = response.contentLength > 0
                ? received / response.contentLength
                : 0.0;
            if (next - progress >= .01 || next == 1) {
              progress = next;
              notifyListeners();
            }
            return bytes;
          }),
        );
      } finally {
        await out.close();
      }
      final check = await Process.run('certutil.exe', [
        '-hashfile',
        file.path,
        'SHA256',
      ]);
      if (check.exitCode != 0 ||
          !check.stdout.toString().replaceAll(' ', '').contains(_hash)) {
        throw const FormatException('Checksum mismatch');
      }
      return file;
    } catch (_) {
      _remove(folder);
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> install() async {
    if (working || !available) return;
    progress = 0;
    _set(UpdatePhase.downloading);
    File? setup;
    try {
      setup = await download();
      _set(UpdatePhase.installing);
      // Setup waits for this app to close before it replaces anything.
      await Process.start(setup.path, [
        '--update',
      ], mode: ProcessStartMode.detached);
    } on FormatException {
      _set(UpdatePhase.available, 'The download was damaged. Try again.');
      return;
    } on ProcessException {
      if (setup != null) _remove(setup.parent);
      _set(UpdatePhase.available, 'Windows blocked the installer.');
      return;
    } catch (_) {
      _set(UpdatePhase.available, 'The download failed. Try again.');
      return;
    }
    await exitApp?.call();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
