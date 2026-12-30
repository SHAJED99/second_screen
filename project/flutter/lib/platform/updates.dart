import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Must match the GitHub release tag, without the leading v.
const appVersion = '0.19.0';

const projectUrl = 'https://github.com/SHAJED99/second_screen';
const setupName = 'TabBridge-Setup-Windows-x64.exe';
const downloadUrl = '$projectUrl/releases/latest/download/$setupName';

/// GitHub shows the project picture only for the project link, so it is first.
const shareMessage =
    'TabBridge: use an Android phone as a second Windows screen over USB.\n'
    '$projectUrl\n\n'
    'Download the latest version for Windows:\n$downloadUrl';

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
    this.api =
        'https://api.github.com/repos/SHAJED99/second_screen/releases/latest',
    this.files = '$projectUrl/releases/download/',
  });
  final String api, files;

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
      final request = await client.getUrl(Uri.parse(api));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode != 200) {
        throw HttpException('GitHub replied ${response.statusCode}');
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 20));
      _read(jsonDecode(body) as Map<String, dynamic>);
      _set(available ? UpdatePhase.available : UpdatePhase.current);
    } catch (_) {
      // An automatic check must not disturb someone who is offline.
      _set(
        available ? UpdatePhase.available : UpdatePhase.idle,
        _quiet ? '' : 'Could not check for updates. Check your internet.',
      );
    } finally {
      client.close(force: true);
    }
  }

  void _read(Map<String, dynamic> release) {
    final tag = (release['tag_name'] as String).replaceFirst('v', '');
    if (!isNewer(tag, appVersion)) {
      latest = '';
      return;
    }
    final asset = (release['assets'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((a) => a['name'] == setupName);
    final url = asset['browser_download_url'] as String;
    final digest = asset['digest'] as String;
    if (!url.startsWith(files) ||
        !RegExp(r'^sha256:[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException('Unexpected release file');
    }
    _url = url;
    _hash = digest.substring(7);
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
