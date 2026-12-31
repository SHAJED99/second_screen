// BE-02 — verify authorisation on each real transport.

@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/platform/device_bridge.dart';

import 'hardware_adb.dart';

void main() {
  useHardwareAdb();

  group('real hardware', () {
    test('every attached device reads as authorised on its transport', () {
      final devices = listDevices();
      expect(devices, isNotEmpty, reason: 'attach a device and re-run');

      for (final device in devices) {
        final wireless =
            device.serial.contains('._adb-tls-connect._tcp') ||
            device.serial.contains(':');
        expect(
          readAuthorisation(device.serial),
          wireless ? Authorisation.authWifi : Authorisation.authUsb,
          reason: device.serial,
        );
      }
    });
  });
}
