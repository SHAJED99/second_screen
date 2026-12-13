// BE-05 — the reference host has no WinUSB accessory driver.

@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/probe_bridge.dart';

import 'hardware_adb.dart';

void main() {
  useHardwareAdb();

  group('real hardware', () {
    test('a USB device on this host: supported, no host driver', () {
      final usb = listDevices().where(
        (d) =>
            !d.serial.contains('._adb-tls-connect._tcp') &&
            !d.serial.contains(':'),
      );
      expect(usb, isNotEmpty, reason: 'attach a device over USB and re-run');

      for (final device in usb) {
        expect(
          probeAoa(device.serial),
          AoaCapability.noHostDriver,
          reason: device.serial,
        );
      }
    });

    test('a Wi-Fi serial stays UNKNOWN — AOA waits for USB', () {
      final wireless = listDevices().where(
        (d) =>
            d.serial.contains('._adb-tls-connect._tcp') ||
            d.serial.contains(':'),
      );
      if (wireless.isEmpty) {
        markTestSkipped('no wireless device attached');
        return;
      }
      for (final device in wireless) {
        expect(probeAoa(device.serial), AoaCapability.unknown);
      }
    });

    test('probing leaves adb in charge of every device', () {
      final before = listDevices().map((d) => d.serial).toSet();
      for (final serial in before) {
        probeAoa(serial);
      }
      expect(listDevices().map((d) => d.serial).toSet(), before);
    });
  });
}
