// BE-06 — exercise the native cache against a simulated build id.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/platform/capability_cache_bridge.dart';
import 'package:tabbridge/platform/device_bridge.dart';

const DeviceCapabilities _denied = DeviceCapabilities(
  uhid: UhidCapability.deniedPolicy,
  aoa: AoaCapability.unknown,
  renderer: RendererCapability.none,
);

void main() {
  late Directory temp;
  late File fakeAdb;

  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('tabbridge_be06_');
    fakeAdb = File('${temp.path}${Platform.pathSeparator}fake-adb.cmd');
    fakeAdb.writeAsStringSync(
      '@echo off\r\n'
      'if "%~2"=="NOT-ATTACHED-SERIAL" (\r\n'
      '  echo error: device not found\r\n'
      '  exit /b 1\r\n'
      ')\r\n'
      'if "%~5"=="ro.build.id" (\r\n'
      '  echo BUILD-2\r\n'
      '  exit /b 0\r\n'
      ')\r\n'
      'echo TB_UHID_OPEN\r\n',
    );
  });
  setUp(() => setAdbPath(fakeAdb.path));
  tearDownAll(() {
    setAdbPath(null);
    temp.deleteSync(recursive: true);
  });

  test('a new build replaces a denial and the next read is cached', () {
    cacheCapabilities('USB01', 'BUILD-1', _denied);
    final before = capabilityProbeCount();

    final first = readCapabilities('USB01');
    expect(first.uhid, UhidCapability.available);
    expect(capabilityProbeCount(), before + 1);
    expect(readCapabilities('USB01'), first);
    expect(capabilityProbeCount(), before + 1);
  });

  test('a cached denial stays in effect for this build', () {
    cacheCapabilities('USB01', 'BUILD-2', _denied);
    final before = capabilityProbeCount();
    expect(readCapabilities('USB01'), _denied);
    expect(capabilityProbeCount(), before);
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

    test('an empty build id is refused', () {
      expect(
        () => cacheCapabilities('ANY-SERIAL', '', _denied),
        throwsA(isA<DeviceBridgeError>()),
      );
    });

    test('an adb that cannot be run is an error', () {
      setAdbPath('${temp.path}${Platform.pathSeparator}missing.exe');
      expect(
        () => readCapabilities('ANY-SERIAL'),
        throwsA(isA<DeviceBridgeError>()),
      );
    });
  });
}
