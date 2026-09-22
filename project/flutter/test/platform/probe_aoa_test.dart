// BE-05 done-when: returns a value for both bound and unbound host-driver
// states.
//
// AOA-PROBE (2026-09-22): probed without taking USB from adb. The device half
// is Android's FEATURE_USB_ACCESSORY over adb's shell; the host half scans the
// driver store and the device nodes Windows already has.
//
// The real host is the unbound case, and a demanding one: it carries a WinUSB
// package for the ADB interfaces of accessory PIDs (MI_01/MI_02) and a
// competitor's non-WinUSB driver on the accessory interface itself. Only a
// scan that reads which interface goes to which service gets it right. The
// bound case plants a package in a test directory, since writing to
// %windir%\INF would change the machine.

@TestOn('windows')
library;

import 'dart:io';
import 'dart:typed_data';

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

String get _sep => Platform.pathSeparator;

late Directory _temp;

/// A stand-in adb whose every command prints [lines].
String _fakeAdb(String name, List<String> lines) {
  final path = '${_temp.path}$_sep$name.cmd';
  File(path).writeAsStringSync(
    '@echo off\r\n${lines.map((l) => 'echo $l').join('\r\n')}\r\n',
  );
  return path;
}

/// A directory holding one INF, UTF-16LE with a BOM as Windows writes them.
String _infDirectory(String name, String inf) {
  final dir = Directory('${_temp.path}$_sep$name')..createSync();
  final units = inf.replaceAll('\n', '\r\n').codeUnits;
  final bytes = BytesBuilder()..add(<int>[0xFF, 0xFE]);
  for (final unit in units) {
    bytes.add(<int>[unit & 0xFF, unit >> 8]);
  }
  File('${dir.path}${_sep}oem1.inf').writeAsBytesSync(bytes.toBytes());
  return dir.path;
}

const List<String> _withAccessory = <String>[
  'feature:android.hardware.usb.accessory',
  'feature:android.hardware.usb.host',
];

const String _winUsbTail = '''
[USB_Install]
Include = winusb.inf
Needs   = WINUSB.NT

[USB_Install.Services]
Include    = winusb.inf
AddService = WinUSB,0x00000002,WinUSB_ServiceInstall
''';

void main() {
  setUpAll(() {
    expect(
      File(_vendorAdb).existsSync(),
      isTrue,
      reason: r'run project\packaging\adb\fetch-adb.ps1 first (ADB-BIN)',
    );
    _temp = Directory.systemTemp.createTempSync('tabbridge_be05_');
    setAdbPath(_vendorAdb);
  });

  tearDownAll(() {
    setAdbPath(null);
    setInfDirectory(null);
    _temp.deleteSync(recursive: true);
  });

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

  group('R-02 — the device half', () {
    tearDown(() => setAdbPath(_vendorAdb));

    test('no accessory feature → UNSUPPORTED, whatever the host has', () {
      setAdbPath(
        _fakeAdb('no_accessory', <String>['feature:android.hardware.usb.host']),
      );
      expect(probeAoa('ANY-SERIAL'), AoaCapability.unsupported);
    });

    test('no feature list at all is no verdict', () {
      setAdbPath(
        _fakeAdb('unauthorised', <String>["error: device unauthorized."]),
      );
      expect(probeAoa('ANY-SERIAL'), AoaCapability.unknown);
    });

    test('an adb that cannot be run is an error', () {
      setAdbPath(r'C:\nonexistent\tabbridge\adb.exe');
      expect(() => probeAoa('ANY-SERIAL'), throwsA(isA<DeviceBridgeError>()));
    });
  });

  group('R-02 — the host half, bound and unbound', () {
    setUp(() => setAdbPath(_fakeAdb('accessory', _withAccessory)));
    tearDown(() {
      setAdbPath(_vendorAdb);
      setInfDirectory(null);
    });

    test('WinUSB bound to the accessory interface → not NO_HOST_DRIVER', () {
      setInfDirectory(
        _infDirectory('bound', '''
[Manufacturer]
%Mfg% = Models, NTamd64

[Models.NTamd64]
%Accessory% = USB_Install, USB\\VID_18D1&PID_2D00
$_winUsbTail'''),
      );
      // Bound, but not TabBridge's signed driver: no AVAILABLE before R-18.
      expect(probeAoa('ANY-SERIAL'), AoaCapability.unknown);
    });

    test('composite accessory interface bound to WinUSB → bound too', () {
      setInfDirectory(
        _infDirectory('bound_composite', '''
[Models.NTamd64]
%Accessory% = USB_Install, USB\\Vid_18D1&Pid_2D01&MI_00 ; lower case too
$_winUsbTail'''),
      );
      expect(probeAoa('ANY-SERIAL'), AoaCapability.unknown);
    });

    test('WinUSB only on the ADB interface → NO_HOST_DRIVER', () {
      setInfDirectory(
        _infDirectory('adb_only', '''
[Models.NTamd64]
%Adb% = USB_Install, USB\\VID_18D1&PID_2D01&MI_01
%Adb% = USB_Install, USB\\VID_18D1&PID_2D05&MI_02
$_winUsbTail'''),
      );
      expect(probeAoa('ANY-SERIAL'), AoaCapability.noHostDriver);
    });

    test('accessory interface bound to another service → NO_HOST_DRIVER', () {
      setInfDirectory(
        _infDirectory('other_service', '''
[Models.NTamd64]
%Other% = Other_Device, USB\\VID_18D1&PID_2D01&MI_00

[Other_Device.NT.Services]
AddService = otherAndroidUsb,0x00000002,Other_Service
'''),
      );
      expect(probeAoa('ANY-SERIAL'), AoaCapability.noHostDriver);
    });

    test('no third-party packages at all → NO_HOST_DRIVER', () {
      final empty = Directory('${_temp.path}${_sep}empty')..createSync();
      setInfDirectory(empty.path);
      expect(probeAoa('ANY-SERIAL'), AoaCapability.noHostDriver);
    });

    test('a store that cannot be read is no verdict, never NO_HOST_DRIVER', () {
      setInfDirectory('${_temp.path}${_sep}does-not-exist');
      expect(probeAoa('ANY-SERIAL'), AoaCapability.unknown);
    });
  });
}
