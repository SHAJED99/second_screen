// BE-06 done-when: second read performs no probe; entry invalidates when the
// device build id changes.
//
// Run against the attached devices. "No probe" is read off the native probe
// counter rather than timing. A build change is simulated by planting an entry
// under a build id the device does not have — the only way to change a real
// device's build is to update its OS.

@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/domain/device/device_identity.dart';
import 'package:tabbridge/platform/capability_cache_bridge.dart';
import 'package:tabbridge/platform/device_bridge.dart';

import 'hardware_adb.dart';

const DeviceCapabilities _denied = DeviceCapabilities(
  uhid: UhidCapability.deniedPolicy,
  aoa: AoaCapability.unknown,
  renderer: RendererCapability.none,
);

late List<DeviceIdentity> _devices;

void main() {
  useHardwareAdb();
  setUpAll(() {
    _devices = listDevices();
    expect(_devices, isNotEmpty, reason: 'attach a device and re-run');
  });

  group('R-04 — probed once per build', () {
    test('the second read performs no probe', () {
      for (final device in _devices) {
        // A stale entry guarantees the first read probes, whatever an earlier
        // test in this process left behind.
        cacheCapabilities(device.serial, 'STALE-BUILD', _denied);

        final before = capabilityProbeCount();
        final first = readCapabilities(device.serial);
        expect(capabilityProbeCount(), before + 1, reason: device.serial);

        final second = readCapabilities(device.serial);
        expect(
          capabilityProbeCount(),
          before + 1,
          reason: '${device.serial}: the second read probed again',
        );
        expect(second, first, reason: device.serial);
      }
    });

    test('a changed build id invalidates the entry', () {
      for (final device in _devices) {
        cacheCapabilities(device.serial, '${device.buildId}-OLD', _denied);

        final before = capabilityProbeCount();
        final read = readCapabilities(device.serial);

        expect(capabilityProbeCount(), before + 1, reason: device.serial);
        expect(
          read.uhid,
          UhidCapability.available,
          reason:
              '${device.serial}: the entry from another build was served '
              'instead of a fresh probe',
        );
      }
    });

    test('DENIED_POLICY is sticky while the build is unchanged', () {
      // ADR N2 / q14: a denial is cached and not retried per connect, even on
      // a device that would now answer AVAILABLE.
      for (final device in _devices) {
        cacheCapabilities(device.serial, device.buildId, _denied);

        final before = capabilityProbeCount();
        expect(readCapabilities(device.serial), _denied, reason: device.serial);
        expect(capabilityProbeCount(), before, reason: device.serial);
      }
    });

    test('every field survives the packing', () {
      const planted = DeviceCapabilities(
        uhid: UhidCapability.deniedPolicy,
        aoa: AoaCapability.noHostDriver,
        renderer: RendererCapability.apk,
      );
      final device = _devices.first;
      cacheCapabilities(device.serial, device.buildId, planted);

      expect(readCapabilities(device.serial), planted);
    });
  });

  group('no verdict, no entry', () {
    test('a serial that is not attached is probed every time', () {
      final before = capabilityProbeCount();

      expect(
        readCapabilities('NOT-ATTACHED-SERIAL').uhid,
        UhidCapability.unknown,
      );
      readCapabilities('NOT-ATTACHED-SERIAL');

      expect(
        capabilityProbeCount(),
        before + 2,
        reason: '"not attached" must never become a cached answer',
      );
    });
  });

  tearDown(() {
    // Leave every device with a real, freshly probed entry.
    for (final device in _devices) {
      cacheCapabilities(device.serial, 'STALE-BUILD', _denied);
      readCapabilities(device.serial);
    }
  });
}
