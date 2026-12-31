// BE-01 — replay adb enumeration and properties without a connected phone.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/device_identity.dart';
import 'package:tabbridge/platform/device_bridge.dart';

void main() {
  late Directory temp;
  late File fakeAdb;

  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('tabbridge_be01_');
    fakeAdb = File('${temp.path}${Platform.pathSeparator}fake-adb.cmd');
  });
  setUp(() => setAdbPath(fakeAdb.path));
  tearDownAll(() {
    setAdbPath(null);
    temp.deleteSync(recursive: true);
  });

  group('ADB-BIN — path selection', () {
    test('the resolved path is the one that was set', () {
      expect(adbPath(), fakeAdb.path);
    });

    test('the default is beside the executable, never PATH', () {
      setAdbPath(null);
      final fallback = adbPath();

      expect(fallback, endsWith('adb\\adb.exe'));
      expect(
        fallback,
        isNot('adb.exe'),
        reason:
            'a bare name would be resolved through PATH, which ADB-BIN '
            'rules out',
      );
    });
  });

  test('only ready devices are listed, with their verbatim identities', () {
    fakeAdb.writeAsStringSync(
      '@echo off\r\n'
      'if "%~1"=="devices" (\r\n'
      '  echo List of devices attached\r\n'
      '  echo USB01\tdevice\r\n'
      '  echo USB02\tunauthorized\r\n'
      '  echo USB03\toffline\r\n'
      '  echo 192.168.1.20:5555\tdevice\r\n'
      '  exit /b 0\r\n'
      ')\r\n'
      'if not "%~4"=="getprop" exit /b 1\r\n'
      'echo [ro.product.manufacturer]: [ TeSt ]\r\n'
      'echo [ro.product.model]: [Model %~2]\r\n'
      'echo [ro.build.version.release]: [13]\r\n'
      'echo [ro.build.version.sdk]: [33]\r\n'
      'echo [ro.build.id]: [ABC]\r\n'
      'echo [ro.product.cpu.abi]: [arm64-v8a]\r\n',
    );

    expect(listDevices(), [
      for (final serial in ['USB01', '192.168.1.20:5555'])
        DeviceIdentity(
          serial: serial,
          manufacturer: ' TeSt ',
          model: 'Model $serial',
          release: '13',
          sdk: 33,
          buildId: 'ABC',
          abi: 'arm64-v8a',
        ),
    ]);
  });

  test('an adb that enumerates nothing gives an empty list', () {
    fakeAdb.writeAsStringSync('@echo off\r\necho List of devices attached\r\n');
    expect(listDevices(), isEmpty);
  });

  test('an adb that cannot be run at all is an error', () {
    setAdbPath('${temp.path}${Platform.pathSeparator}missing.exe');
    expect(() => listDevices(), throwsA(isA<Exception>()));
  });
}
