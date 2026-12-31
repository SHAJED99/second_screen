// INT-02 — the guard for R-17 / ADR D-08:
//
//   "no platform-driver logic in Dart. The Flutter layer consumes a
//    capability/state contract and issues intents; it never speaks to a
//    driver."
//
// A convention that is only written down erodes. This test reads lib/ and
// fails when Dart starts reaching the platform directly, so the boundary is
// enforced by the build rather than by review.
//
// It checks structure, not keywords: a method named probeUhid is fine — that
// is the capability contract D-05 requires. Loading a library, spawning a
// process or opening a device from Dart is not.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The one place allowed to speak FFI. Everything else goes through it.
const String _boundary = 'lib/platform/';

/// Pure types. These must not depend on the boundary, or the domain stops
/// being testable without a DLL.
const String _domain = 'lib/domain/';

/// Ways Dart could reach the platform directly, and why each is refused.
const Map<String, String> _forbiddenOutsideBoundary = <String, String>{
  "import 'dart:ffi'":
      'FFI belongs behind lib/platform/; D-08 keeps driver calls native',
  'DynamicLibrary':
      'loading a native library directly bypasses the platform boundary',
  'Process.run':
      'shelling out (adb, drivers, device tools) is the native side\'s job',
  'Process.start':
      'shelling out (adb, drivers, device tools) is the native side\'s job',
  'MethodChannel':
      'the channel is declared in lib/platform/contract.dart, not ad hoc',
};

List<File> _dartFilesUnder(String relative) {
  final dir = Directory(relative);
  if (!dir.existsSync()) return <File>[];
  return dir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();
}

/// Forward slashes, so the checks read the same on any platform.
String _posix(String path) => path.replaceAll(r'\', '/');

void main() {
  group('R-17 / D-08 — Dart never speaks to the platform', () {
    late List<File> libFiles;

    setUpAll(() {
      libFiles = _dartFilesUnder('lib');
      expect(
        libFiles,
        isNotEmpty,
        reason:
            'found no Dart sources under lib/ — the guard would pass '
            'vacuously, which is worse than failing',
      );
    });

    test('only lib/platform/ touches FFI, processes or channels', () {
      final violations = <String>[];

      for (final file in libFiles) {
        final path = _posix(file.path);
        if (path.contains(_boundary)) continue;

        final source = file.readAsStringSync();
        for (final entry in _forbiddenOutsideBoundary.entries) {
          if (source.contains(entry.key)) {
            violations.add('$path uses ${entry.key} — ${entry.value}');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'platform access escaped lib/platform/:\n'
            '  ${violations.join('\n  ')}',
      );
    });

    test('the domain layer does not depend on the platform layer', () {
      final violations = <String>[];

      for (final file in libFiles) {
        final path = _posix(file.path);
        if (!path.contains(_domain)) continue;

        final source = file.readAsStringSync();
        if (source.contains('platform/') || source.contains('dart:ffi')) {
          violations.add(path);
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'these domain files reach into the platform layer, so they '
            'can no longer be tested without a native build:\n'
            '  ${violations.join('\n  ')}',
      );
    });

    test('the guard actually sees the boundary it is guarding', () {
      // A guard that inspects nothing passes forever. Prove lib/platform/
      // exists and does use FFI, so the exemption above is load-bearing.
      final boundaryFiles = _dartFilesUnder('lib/platform');

      expect(boundaryFiles, isNotEmpty);
      expect(
        boundaryFiles.any((f) => f.readAsStringSync().contains("dart:ffi")),
        isTrue,
        reason:
            'lib/platform/ no longer uses FFI — either the boundary moved '
            'or this guard is checking the wrong directory',
      );
    });
  });
}
