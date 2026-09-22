// BE-04 done-when: returns AVAILABLE or DENIED_POLICY; never throws on
// denial.
//
// AVAILABLE is checked on every attached device. DENIED_POLICY cannot be
// produced on demand — no attached device's OEM denies /dev/uhid — so a
// stand-in adb replays what a real device's shell printed when the same
// construct was pointed at a path its policy denies (captured from both
// attached devices while writing this task):
//
//   /system/bin/sh: can't create /dev/block/by-name/boot_a: Permission denied
//   TB_UHID_DENIED

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/probe_bridge.dart';

/// The copy fetch-adb.ps1 places, relative to project/flutter.
final String _vendorAdb = [
  '..',
  'packaging',
  'adb',
  'vendor',
  'adb.exe',
].join(Platform.pathSeparator);

late Directory _temp;

/// A stand-in adb whose `shell` prints [lines].
String _fakeAdb(String name, List<String> lines) {
  final path = '${_temp.path}${Platform.pathSeparator}$name.cmd';
  File(path).writeAsStringSync(
    '@echo off\r\n'
    '${lines.map((l) => 'echo $l').join('\r\n')}\r\n',
  );
  return path;
}

void main() {
  setUpAll(() {
    expect(
      File(_vendorAdb).existsSync(),
      isTrue,
      reason: r'run project\packaging\adb\fetch-adb.ps1 first (ADB-BIN)',
    );
    _temp = Directory.systemTemp.createTempSync('tabbridge_be04_');
    setAdbPath(_vendorAdb);
  });

  tearDownAll(() {
    setAdbPath(null);
    _temp.deleteSync(recursive: true);
  });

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

  group('R-01 — denial is an answer', () {
    tearDown(() => setAdbPath(_vendorAdb));

    test('a policy denial is DENIED_POLICY, not an exception', () {
      setAdbPath(
        _fakeAdb('denied', <String>[
          '/system/bin/sh: can\'t create /dev/uhid: Permission denied',
          'TB_UHID_DENIED',
        ]),
      );

      late UhidCapability result;
      expect(() => result = probeUhid('ANY-SERIAL'), returnsNormally);
      expect(result, UhidCapability.deniedPolicy);
    });

    test('an open is AVAILABLE', () {
      setAdbPath(_fakeAdb('opened', <String>['TB_UHID_OPEN']));
      expect(probeUhid('ANY-SERIAL'), UhidCapability.available);
    });

    test('adb talking about itself is not a verdict', () {
      setAdbPath(
        _fakeAdb('adb_error', <String>["error: device 'X' not found"]),
      );
      expect(probeUhid('ANY-SERIAL'), UhidCapability.unknown);
    });

    test('an adb that cannot be run is an error', () {
      setAdbPath(r'C:\nonexistent\tabbridge\adb.exe');
      expect(() => probeUhid('ANY-SERIAL'), throwsA(isA<DeviceBridgeError>()));
    });
  });
}
