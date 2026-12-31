import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../features/tray/tray_controller.dart';

final profile = Platform.environment['APPDATA'];
final startup = File(
  '$profile\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\TabBridge USB.lnk',
);
final link = File(
  '$profile\\Microsoft\\Windows\\Start Menu\\Programs\\TabBridge USB.lnk',
);
final config = File('$profile\\TabBridge\\display.json');

class Session extends ChangeNotifier {
  Session({this.setup = false, String? installDirectory})
    : base = installDirectory ?? File(Platform.resolvedExecutable).parent.path;
  final String base;
  TrayController? tray;
  static const scales = <String, String>{
    'match': 'Match main display',
    'windows': 'Windows recommended',
    '100': '100%',
    '125': '125%',
    '150': '150%',
    '175': '175%',
    '200': '200%',
  };
  String scale = 'match';
  // Driver installation must never be triggered by a legacy saved preference.
  bool useMtt = false;
  bool get requestMtt => !setup && extend && useMtt;
  bool safeArea = false;
  // Share copied text with the phone while connected.
  bool clipboard = true;
  bool occupied = false;
  // Input Only: share the mouse and keyboard without any video.
  bool input = false, onPhone = false;
  String side = 'right';
  bool setup,
      done = false,
      extend = true,
      touch = true,
      login = false,
      checking = false,
      busy = false,
      stopping = false;
  int fps = 60, height = 1080, stage = 1;
  String device = '',
      hint = 'Looking for a USB phone…',
      state = '',
      error = '',
      resolution = '',
      rate = '–',
      speed = '–',
      latency = '–';
  Process? worker;
  Directory? signal;
  Timer? timer;
  void init() {
    login = startup.existsSync();
    try {
      restorePreferences(jsonDecode(config.readAsStringSync()));
    } catch (_) {}
    probe();
    timer = Timer.periodic(const Duration(seconds: 3), (_) => probe());
  }

  void restorePreferences(Map<String, dynamic> saved) {
    if (scales.containsKey(saved['scale'])) scale = saved['scale'] as String;
    useMtt = false;
    safeArea = saved['safeArea'] == true;
    clipboard = saved['clipboard'] != false;
    input = saved['input'] == true;
    extend = !input && saved['extend'] != false;
    side = saved['side'] == 'left' ? 'left' : 'right';
    touch = saved['touch'] != false;
    fps = saved['fps'] == 30 ? 30 : 60;
    height = saved['height'] == 720 ? 720 : 1080;
  }

  void change(VoidCallback update) {
    update();
    try {
      config.parent.createSync(recursive: true);
      config.writeAsStringSync(
        jsonEncode({
          'scale': scale,
          'safeArea': safeArea,
          'clipboard': clipboard,
          'extend': extend,
          'input': input,
          'side': side,
          'touch': touch,
          'fps': fps,
          'height': height,
        }),
      );
    } on FileSystemException {
      error = 'Could not save preferences.';
    }
    notifyListeners();
  }

  void setSafeArea(bool enabled) =>
      _setLive('safe-area', enabled, () => safeArea = enabled);

  void setClipboard(bool enabled) =>
      _setLive('clipboard', enabled, () => clipboard = enabled);

  /// Changes a setting that also applies to the open session.
  void _setLive(String name, bool enabled, VoidCallback update) {
    try {
      final dir = signal;
      if (dir != null && !stopping) mark(dir, name, enabled);
      change(update);
    } on FileSystemException {
      error = 'Could not update the open session. Reconnect and retry.';
      notifyListeners();
    }
  }

  void mark(Directory dir, String name, bool enabled) {
    final marker = File('${dir.path}/$name');
    if (enabled) {
      marker.createSync();
    } else if (marker.existsSync()) {
      marker.deleteSync();
    }
  }

  void setLogin(bool value) {
    try {
      if (value) {
        startup.parent.createSync(recursive: true);
        link.copySync(startup.path);
      } else if (startup.existsSync()) {
        startup.deleteSync();
      }
      login = value;
    } on FileSystemException {
      error = 'Could not update the Windows startup shortcut.';
    }
    notifyListeners();
  }

  void refresh() {
    notifyListeners();
    tray?.updateStatus(
      deviceCount: device.isEmpty ? 0 : 1,
      activeModes: resolution.isEmpty && !(input && state.isNotEmpty) ? 0 : 1,
    );
  }

  Future<void> probe() async {
    if (checking || busy) return;
    checking = true;
    try {
      final r = await Process.run('$base\\engine\\adb.exe', [
        '-d',
        'shell',
        'getprop',
        'ro.product.model',
      ]).timeout(const Duration(seconds: 8));
      device = r.exitCode == 0 ? r.stdout.toString().trim() : '';
      occupied = false;
      if (device.isNotEmpty) {
        final tunnels = await Process.run('$base\\engine\\adb.exe', [
          'forward',
          '--list',
        ]);
        occupied = tunnels.stdout.toString().contains(
          'localabstract:tabbridge_',
        );
      }
      final why = r.stderr.toString();
      hint = why.contains('unauthorized')
          ? 'Unlock your phone and allow USB debugging.'
          : why.contains('more than one')
          ? 'Connect only one USB phone.'
          : 'Connect with a data cable and enable USB debugging.';
    } catch (_) {
      device = '';
      hint = 'USB service unavailable. Run setup again.';
    } finally {
      checking = false;
    }
    refresh();
    if (setup && !done && device.isNotEmpty && error.isEmpty && !busy) {
      await start();
    }
  }

  // Only remember pane ratios that the ordinary modes cannot approximate.
  // Keep these suggestions local to this session and device.
  final Map<String, List<int>> _panes = {};
  bool fitting = false;
  String fitStatus = '';

  List<int> get paneWidths {
    final recent = _panes[device] ?? const <int>[];
    final defaults = device == '23073RPBFG' ? [2256, 2352] : [776, 2256];
    return {...recent, ...defaults}.take(2).toList();
  }

  void recordPane(int w, int h) {
    if (w <= 0 || h <= 0 || w > 16384 || h > 16384) return;
    final ratio = w > h ? w / h : h / w;
    if (ratio > 2560 / 720 ||
        [4 / 3, 1.6, 16 / 9, 20 / 9].any((r) => (r / ratio - 1).abs() < .025)) {
      return;
    }
    final width = (ratio * 90).round() * 8;
    final recent = _panes.putIfAbsent(device, () => []);
    recent.removeWhere((old) => (old / width - 1).abs() < .025);
    recent.insert(0, width);
    if (recent.length > 2) recent.removeLast();
  }

  Future<void> fitPane({required bool restore}) async {
    if (setup || busy || fitting || occupied || useMtt) return;
    fitting = true;
    fitStatus = 'Approve the Windows prompt to update Amyuni.';
    refresh();
    try {
      final result = await Process.run(
        '$base\\engine\\TabBridge.exe',
        restore
            ? ['--restore-pane']
            : ['--fit-pane', for (final w in paneWidths) '$w'],
        workingDirectory: '$base\\engine',
        environment: {'PYTHONIOENCODING': 'utf-8'},
      );
      final message = result.stdout.toString().trim();
      if (result.exitCode == 0 && message.contains('MODES READY')) {
        fitStatus = restore
            ? 'Original modes restored.'
            : 'Modes verified. Connect with Extend.';
      } else {
        fitStatus = message.isEmpty ? 'Update cancelled or failed.' : message;
      }
    } on ProcessException {
      fitStatus = 'Could not start the mode helper.';
    } finally {
      fitting = false;
      refresh();
    }
  }

  void line(String text) {
    if (text.startsWith('VIEWPORT ')) {
      final parts = text.split(' ');
      if (parts.length == 3) {
        recordPane(int.tryParse(parts[1]) ?? 0, int.tryParse(parts[2]) ?? 0);
      }
    }
    if (text == 'READY') {
      stage = 4;
    }
    if (text.startsWith('INPUT ')) {
      onPhone = text == 'INPUT PHONE';
      state = onPhone ? 'Controlling your phone' : 'Controlling Windows';
    } else if (text == 'FALLBACK Amyuni') {
      useMtt = false;
      state = 'Using Amyuni';
    } else if (text.startsWith('STATS ')) {
      final f = text.split(' ');
      if (f.length != 6) return;
      resolution = '${f[1]} × ${f[2]}';
      rate = f[3];
      speed = f[4];
      latency = f[5];
      state = 'Streaming';
    } else if (text.startsWith('Installing TabBridge')) {
      stage = 2;
      state = 'Installing the Android app…';
    } else if (text.startsWith('DRIVER')) {
      stage = 3;
      state = 'Checking the Windows display driver…';
    } else if (text.startsWith('Approve')) {
      state = 'Approve the Windows driver prompt.';
    } else if (text.startsWith('Waiting')) {
      state = 'Waiting for the same phone to reconnect…';
      onPhone = false;
      clearStats();
    } else if (text == 'PAUSED') {
      state = 'Paused. Unlock Windows or close the admin prompt.';
      clearStats();
    } else if (text.startsWith('TabBridge:')) {
      error = text.substring(10).trim();
    } else if (text.contains(' fps -> ')) {
      state = 'Waiting for video…';
      clearStats();
    }
    refresh();
  }

  void clearStats() {
    resolution = '';
    rate = speed = latency = '–';
  }

  Future<void> start() async {
    if (busy || fitting || device.isEmpty || (occupied && !setup)) return;
    if (setup) stage = 2;
    busy = true;
    error = '';
    state = 'Connecting…';
    stopping = false;
    refresh();
    try {
      final folder = Directory.systemTemp.createTempSync('tabbridge-');
      signal = folder;
      mark(folder, 'safe-area', safeArea);
      mark(folder, 'clipboard', clipboard);
      final p = await Process.start(
        '$base\\engine\\TabBridge.exe',
        [
          '--ui',
          '--session',
          folder.path,
          pid.toString(),
          if (setup) '--setup',
          if (extend || setup) '--scale=$scale',
          if (requestMtt) '--mtt',
          if (input && !setup) '--input=$side',
          if (!extend && !input && !setup) '--mirror',
          if (touch && extend) '--touch',
          '--fps',
          '$fps',
          '--height',
          '$height',
        ],
        workingDirectory: '$base\\engine',
        environment: {'PYTHONIOENCODING': 'utf-8', 'PYTHONUNBUFFERED': '1'},
      );
      worker = p;
      if (stopping) cancelSignal();
      String last = '';
      final err = p.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach((s) {
            if (s.isNotEmpty) last = s;
          });
      await p.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach(line);
      final code = await p.exitCode;
      await err;

      if (!stopping && code != 0 && error.isEmpty) {
        error = last.isEmpty
            ? 'Connection failed. Unlock the phone and retry.'
            : last;
      }
      if (setup && code == 0 && !stopping && stage != 4) {
        error = 'The sender exited before setup completed. Please retry.';
      }
      if (setup && code == 0 && !stopping && stage == 4) {
        done = true;
        stage = 4;
      }
    } catch (e) {
      error = 'Could not start the USB sender. $e';
    } finally {
      cancelSignal();
      worker = null;
      busy = false;
      state = '';
      onPhone = false;
      stopping = false;
      clearStats();
      refresh();
    }
  }

  void cancelSignal() {
    final dir = signal;
    if (dir != null && dir.existsSync()) {
      mark(dir, 'safe-area', false);
      mark(dir, 'clipboard', false);
      dir.deleteSync();
    }
    signal = null;
  }

  Future<void> stop() async {
    stopping = true;
    notifyListeners();
    try {
      final p = worker;
      if (p != null) {
        cancelSignal();
        await p.exitCode.timeout(const Duration(seconds: 10));
      }
    } catch (_) {}
  }

  void dashboard() {
    setup = false;
    error = '';
    refresh();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }
}
