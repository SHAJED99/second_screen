// BE-02 done-when: unauthorised device → UNAUTHORISED, not an exception.
//
// The attached devices cover the authorised half, over USB and over Wi-Fi.
// The unauthorised half uses a stand-in adb that prints a canned listing:
// making a real device unauthorised means revoking its key, which would wipe
// user state (a hard block), so the parser is exercised on adb's own format
// instead.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/platform/device_bridge.dart';

/// The copy fetch-adb.ps1 places, relative to project/flutter.
final String _vendorAdb = [
  '..',
  'packaging',
  'adb',
  'vendor',
  'adb.exe',
].join(Platform.pathSeparator);

/// `adb devices` output covering every state adb reports, tab-separated as
/// adb prints it.
const String _cannedListing = '''
List of devices attached
USBSERIAL01\tdevice
UNAUTHSERIAL\tunauthorized
OFFLINESERIAL\toffline
adb-XYZ-abc._adb-tls-connect._tcp\tdevice
192.168.1.20:5555\tdevice
192.168.1.21:5555\tunauthorized
''';

late Directory _temp;
late String _fakeAdb;

void main() {
  setUpAll(() {
    expect(
      File(_vendorAdb).existsSync(),
      isTrue,
      reason: r'run project\packaging\adb\fetch-adb.ps1 first (ADB-BIN)',
    );

    _temp = Directory.systemTemp.createTempSync('tabbridge_be02_');
    _fakeAdb = '${_temp.path}${Platform.pathSeparator}fake-adb.cmd';
    final echoes = _cannedListing
        .trim()
        .split('\n')
        .map((line) => 'echo $line')
        .join('\r\n');
    File(_fakeAdb).writeAsStringSync(
      '@echo off\r\n'
      'if not "%~1"=="devices" exit /b 1\r\n'
      '$echoes\r\n',
    );
  });

  tearDownAll(() {
    setAdbPath(null);
    _temp.deleteSync(recursive: true);
  });

  group('R-07 — adb states map onto the Authorisation axis', () {
    setUp(() => setAdbPath(_fakeAdb));
    tearDown(() => setAdbPath(_vendorAdb));

    test('an unauthorised device is UNAUTHORISED, not an exception', () {
      late Authorisation result;
      expect(
        () => result = readAuthorisation('UNAUTHSERIAL'),
        returnsNormally,
      );
      expect(result, Authorisation.unauthorised);
    });

    test('an unauthorised wireless device is UNAUTHORISED too', () {
      expect(
        readAuthorisation('192.168.1.21:5555'),
        Authorisation.unauthorised,
      );
    });

    test('a ready USB device is AUTH_USB', () {
      expect(readAuthorisation('USBSERIAL01'), Authorisation.authUsb);
    });

    test('a ready wireless device is AUTH_WIFI, by either serial shape', () {
      expect(
        readAuthorisation('adb-XYZ-abc._adb-tls-connect._tcp'),
        Authorisation.authWifi,
      );
      expect(readAuthorisation('192.168.1.20:5555'), Authorisation.authWifi);
    });

    test('offline says nothing about the key, so it is UNKNOWN', () {
      expect(readAuthorisation('OFFLINESERIAL'), Authorisation.unknown);
    });

    test('a serial adb does not list is UNKNOWN, not an error', () {
      expect(readAuthorisation('NOT-ATTACHED'), Authorisation.unknown);
    });

    test('serials match exactly, never by prefix', () {
      expect(readAuthorisation('USBSERIAL0'), Authorisation.unknown);
    });
  });

  group('R-07 — failure stays distinguishable from an answer', () {
    test('an adb that cannot be run is an error', () {
      setAdbPath(r'C:\nonexistent\tabbridge\adb.exe');
      expect(
        () => readAuthorisation('USBSERIAL01'),
        throwsA(isA<DeviceBridgeError>()),
      );
      setAdbPath(_vendorAdb);
    });
  });

  group('real hardware', () {
    setUp(() => setAdbPath(_vendorAdb));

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
