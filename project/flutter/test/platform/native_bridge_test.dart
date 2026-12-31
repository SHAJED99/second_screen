// OPS-03 done-when: a no-op call crosses Dart -> native Windows C ABI -> Dart
// and returns successfully.
//
// Requires `fvm flutter build windows --debug` to have produced
// tabbridge_native.dll. The test fails loudly rather than skipping, so a
// broken boundary cannot pass silently.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/platform/native_bridge.dart';

void main() {
  group('native boundary', () {
    test('probe() crosses into native and returns the sentinel', () {
      final bridge = NativeBridge.open();

      expect(
        bridge.probe(),
        kTabBridgeProbeOk,
        reason:
            'the native library loaded but tabbridge_probe returned an '
            'unexpected value — the C ABI and the Dart signature disagree',
      );
    });

    test('probe() is stable across calls', () {
      final bridge = NativeBridge.open();

      expect(bridge.probe(), bridge.probe());
    });

    test('the library sits beside the runner executable', () {
      // Guards the CMake RUNTIME_OUTPUT_DIRECTORY wiring: if the DLL stops
      // landing next to tabbridge.exe, the shipped app cannot load it even
      // though the test above would still pass from the build directory.
      final beside = File(
        [
          'build',
          'windows',
          'x64',
          'runner',
          'Debug',
          'tabbridge_native.dll',
        ].join(Platform.pathSeparator),
      );

      expect(
        beside.existsSync(),
        isTrue,
        reason: 'tabbridge_native.dll is not in the runner output directory',
      );
    });
  });
}
