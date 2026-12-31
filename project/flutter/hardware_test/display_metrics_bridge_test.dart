// BE-03 done-when: returns the device's real w/h/density.
//
// "Real" is checked against adb itself on every attached device: the bridge
// must agree with the Physical lines `wm` prints, and must never return an
// Override line — both attached devices at the time of writing carry an
// override density, so that case is exercised, not assumed.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/display_metrics.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/native_json.dart';

import 'hardware_adb.dart';

String _wm(String serial, String what) =>
    Process.runSync(vendorAdb, <String>[
          '-s',
          serial,
          'shell',
          'wm',
          what,
        ]).stdout
        as String;

int? _after(String output, String label) {
  final match = RegExp('^$label: (\\d+)', multiLine: true).firstMatch(output);
  return match == null ? null : int.parse(match.group(1)!);
}

void main() {
  useHardwareAdb();

  group('R-15 — the real panel, on every attached device', () {
    test('matches the Physical values adb reports', () {
      final devices = listDevices();
      expect(devices, isNotEmpty, reason: 'attach a device and re-run');

      for (final device in devices) {
        final size = RegExp(
          r'^Physical size: (\d+)x(\d+)',
          multiLine: true,
        ).firstMatch(_wm(device.serial, 'size'))!;
        final expected = DisplayMetrics(
          width: int.parse(size.group(1)!),
          height: int.parse(size.group(2)!),
          density: _after(_wm(device.serial, 'density'), 'Physical density')!,
        );

        expect(
          readDisplayMetrics(device.serial),
          expected,
          reason: device.serial,
        );
      }
    });

    test('an override density is never mistaken for the panel', () {
      var overrides = 0;
      for (final device in listDevices()) {
        final density = _wm(device.serial, 'density');
        final override = _after(density, 'Override density');
        final physical = _after(density, 'Physical density');
        if (override == null || override == physical) continue;

        overrides++;
        expect(
          readDisplayMetrics(device.serial).density,
          physical,
          reason: '${device.serial} returned its override $override',
        );
      }
      if (overrides == 0) {
        markTestSkipped('no attached device has an override density');
      }
    });
  });

  group('failure is an error, never a guess', () {
    test('a serial that is not attached throws', () {
      expect(
        () => readDisplayMetrics('NOT-ATTACHED-SERIAL'),
        throwsA(isA<NativeJsonError>()),
      );
    });
  });
}
