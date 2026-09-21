// OPS-03 — minimal proof that the native socket is wired.
//
// This is NOT the platform contract. SH-04 defines the real method/event
// schema; this file exists only to demonstrate Dart -> native -> Dart and
// must stay free of domain types, device state and transport logic.
//
// Uses `dart:ffi` from the SDK only — no package dependency is needed for a
// boundary this small.

import 'dart:ffi';
import 'dart:io';

/// Sentinel returned by the native `tabbridge_probe`.
/// Mirrors `TABBRIDGE_PROBE_OK` in tabbridge_native.h.
const int kTabBridgeProbeOk = 0x7AB0;

typedef _ProbeNative = Int32 Function();
typedef _ProbeDart = int Function();

/// Thrown when the native library cannot be located or opened.
class NativeBridgeUnavailable implements Exception {
  NativeBridgeUnavailable(this.message);

  final String message;

  @override
  String toString() => 'NativeBridgeUnavailable: $message';
}

/// The one no-op call across the boundary.
class NativeBridge {
  NativeBridge._(this._probe);

  final _ProbeDart _probe;

  static NativeBridge? _instance;

  /// Opens the native library and binds the probe symbol.
  /// Throws [NativeBridgeUnavailable] if it cannot be found.
  static NativeBridge open() =>
      _instance ??= NativeBridge._(_lookupProbe(_openLibrary()));

  /// Calls across the boundary. Returns [kTabBridgeProbeOk] when wired.
  int probe() => _probe();

  static const String _libraryName = 'tabbridge_native.dll';

  static DynamicLibrary _openLibrary() {
    if (!Platform.isWindows) {
      throw NativeBridgeUnavailable(
        'the native boundary is Windows-only in OPS-03; Android native work '
        'is deferred (see project/native/README.md)',
      );
    }
    final tried = <String>[];
    for (final candidate in _candidatePaths()) {
      tried.add(candidate);
      if (File(candidate).existsSync()) {
        return DynamicLibrary.open(candidate);
      }
    }
    throw NativeBridgeUnavailable(
      'could not find $_libraryName. Run `fvm flutter build windows --debug` '
      'first. Looked in:\n  ${tried.join('\n  ')}',
    );
  }

  /// Beside the running executable first (the real app), then the build
  /// output (so `flutter test` can reach it without launching the app).
  static Iterable<String> _candidatePaths() sync* {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    yield '$exeDir${Platform.pathSeparator}$_libraryName';
    for (final config in const ['Debug', 'Profile', 'Release']) {
      yield [
        'build',
        'windows',
        'x64',
        'runner',
        config,
        _libraryName,
      ].join(Platform.pathSeparator);
    }
  }

  static _ProbeDart _lookupProbe(DynamicLibrary library) =>
      library.lookupFunction<_ProbeNative, _ProbeDart>('tabbridge_probe');
}
