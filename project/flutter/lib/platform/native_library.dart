/// Locating and opening `tabbridge_native.dll`.
///
/// Extracted from native_bridge.dart when BE-12 added a second consumer: two
/// copies of the search order would be two places to get it wrong.
library;

import 'dart:ffi';
import 'dart:io';

/// Thrown when the native library cannot be located or opened.
class NativeBridgeUnavailable implements Exception {
  NativeBridgeUnavailable(this.message);

  final String message;

  @override
  String toString() => 'NativeBridgeUnavailable: $message';
}

const String _libraryName = 'tabbridge_native.dll';

DynamicLibrary? _opened;

/// Opens the native library once per isolate.
/// Throws [NativeBridgeUnavailable] if it cannot be found.
DynamicLibrary openNativeLibrary() => _opened ??= _open();

DynamicLibrary _open() {
  if (!Platform.isWindows) {
    throw NativeBridgeUnavailable(
      'the native boundary is Windows-only; Android native work is deferred '
      '(see project/native/README.md)',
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

/// Beside the running executable first (the real app), then the build output
/// (so `flutter test` can reach it without launching the app).
Iterable<String> _candidatePaths() sync* {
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
