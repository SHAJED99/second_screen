// BE-04 — the reference devices permit opening /dev/uhid.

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
    test('every attached device answers AVAILABLE or DENIED_POLICY', () {
      final devices = listDevices();
      expect(devices, isNotEmpty, reason: 'attach a device and re-run');

      for (final device in devices) {
        expect(
          probeUhid(device.serial),
          anyOf(UhidCapability.available, UhidCapability.deniedPolicy),
          reason: device.serial,
        );
      }
    });

    test('the attached devices open /dev/uhid', () {
      // Both devices on this bench (Xiaomi D3, Pixel 8 Pro) were checked by
      // hand to open /dev/uhid as shell. If a new device is attached whose
      // OEM denies it, this is the test to revisit, not the probe.
      for (final device in listDevices()) {
        expect(
          probeUhid(device.serial),
          UhidCapability.available,
          reason: device.serial,
        );
      }
    });

    test('a serial that is not attached is UNKNOWN — no verdict', () {
      expect(probeUhid('NOT-ATTACHED-SERIAL'), UhidCapability.unknown);
    });
  });
}
