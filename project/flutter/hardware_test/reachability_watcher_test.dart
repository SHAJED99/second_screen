// BE-10 — the first poll in this test process sees every attached device.

@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/reachability.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/reachability_bridge.dart';

import 'hardware_adb.dart';

void main() {
  useHardwareAdb();

  group('real hardware', () {
    test('attached devices surface on their transport', () {
      final devices = listDevices();
      expect(devices, isNotEmpty, reason: 'attach a device and re-run');

      final changes = pollReachability();
      for (final device in devices) {
        final wireless =
            device.serial.contains('._adb-tls-connect._tcp') ||
            device.serial.contains(':');
        expect(
          changes,
          contains((
            serial: device.serial,
            reachability: wireless
                ? Reachability.reachable
                : Reachability.usbPresent,
          )),
          reason: device.serial,
        );
      }
    });
  });
}
