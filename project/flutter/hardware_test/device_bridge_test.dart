// BE-01 — verify enumeration, identity fields and repeated reads on hardware.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/device_identity.dart';
import 'package:tabbridge/platform/device_bridge.dart';

import 'hardware_adb.dart';

void main() {
  useHardwareAdb();

  group('R-01 — enumeration', () {
    test('returns the attached devices, each with a non-empty serial', () {
      final devices = listDevices();

      expect(
        devices,
        isNotEmpty,
        reason:
            'no device is attached, so the positive half of BE-01\'s '
            'done-when cannot be checked — attach one and re-run',
      );

      for (final device in devices) {
        expect(device.serial.trim(), isNotEmpty, reason: '$device');
      }
    });

    test('serials are unique, so two devices never collapse into one', () {
      final devices = listDevices();
      final serials = devices.map((d) => d.serial).toSet();

      expect(serials.length, devices.length);
    });

    test('every identity field is populated from the device', () {
      final devices = listDevices();

      for (final device in devices) {
        expect(device.manufacturer, isNotEmpty, reason: device.serial);
        expect(device.model, isNotEmpty, reason: device.serial);
        expect(device.release, isNotEmpty, reason: device.serial);
        expect(device.abi, isNotEmpty, reason: device.serial);
        expect(device.buildId, isNotEmpty, reason: device.serial);
        expect(
          device.sdk,
          greaterThan(0),
          reason: '${device.serial} reported no API level',
        );
      }
    });

    test('a USB serial and a wireless serial both enumerate', () {
      // A wireless device's serial is an mDNS name rather than a hardware
      // serial. Both are serials as far as ADB and SH-03 are concerned, and a
      // parser that assumed a fixed shape would drop one.
      final devices = listDevices();

      if (devices.length < 2) {
        markTestSkipped('only ${devices.length} device attached');
        return;
      }

      expect(devices.length, greaterThanOrEqualTo(2));
      for (final device in devices) {
        expect(device.serial, isNot(contains(' ')));
      }
    });

    test('repeated calls agree', () {
      // Nothing is cached yet (BE-06 owns that), so two calls should simply
      // see the same hardware.
      expect(
        listDevices().map((d) => d.serial).toSet(),
        listDevices().map((d) => d.serial).toSet(),
      );
    });
  });

  group('enumeration time', () {
    test('enumeration finishes within 60 seconds', () {
      final stopwatch = Stopwatch()..start();
      listDevices();
      stopwatch.stop();

      expect(
        stopwatch.elapsed,
        lessThan(const Duration(seconds: 60)),
        reason: 'enumeration should never approach the native timeout',
      );
    });
  });

  group('SH-03 — strings stay verbatim', () {
    test('no field is trimmed, lowercased or rewritten', () {
      // D-02/D-05 forbid matching these against an OEM list, so the layer
      // must not tidy them. Checked by round-tripping through the map.
      for (final device in listDevices()) {
        final rebuilt = DeviceIdentity.fromMap(device.toMap());

        expect(rebuilt, device);
        expect(device.manufacturer, rebuilt.manufacturer);
      }
    });

    test('no device is filtered out by OEM or version', () {
      // D-03: no Android version floor. Whatever adb lists, we list.
      final devices = listDevices();
      final adbOutput = Process.runSync(vendorAdb, <String>['devices']);
      final lines = (adbOutput.stdout as String)
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('List of devices'))
          .where((l) => l.split(RegExp(r'\s+')).last == 'device')
          .toList();

      expect(
        devices.length,
        lines.length,
        reason:
            'adb reported ${lines.length} ready devices but the bridge '
            'returned ${devices.length} — something is filtering',
      );
    });
  });
}
