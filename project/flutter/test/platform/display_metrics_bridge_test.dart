// BE-03 — physical panel metrics from staged adb shell output.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/display_metrics.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/native_json.dart';

void main() {
  late Directory temp;
  late File fakeAdb;

  setUpAll(() {
    temp = Directory.systemTemp.createTempSync('tabbridge_be03_');
    fakeAdb = File('${temp.path}${Platform.pathSeparator}fake-adb.cmd');
  });
  setUp(() => setAdbPath(fakeAdb.path));
  tearDownAll(() {
    setAdbPath(null);
    temp.deleteSync(recursive: true);
  });

  test('physical dimensions and density win over overrides', () {
    fakeAdb.writeAsStringSync(
      '@echo off\r\n'
      'if "%~5"=="size" echo Physical size: 1080x2400\r\n'
      'if "%~5"=="size" echo Override size: 720x1600\r\n'
      'if "%~5"=="density" echo Physical density: 440\r\n'
      'if "%~5"=="density" echo Override density: 360\r\n',
    );
    expect(
      readDisplayMetrics('USB01'),
      const DisplayMetrics(width: 1080, height: 2400, density: 440),
    );
  });

  test('override values alone are insufficient', () {
    fakeAdb.writeAsStringSync(
      '@echo off\r\n'
      'echo Override size: 720x1600\r\n'
      'echo Override density: 360\r\n',
    );
    expect(() => readDisplayMetrics('USB01'), throwsA(isA<NativeJsonError>()));
  });

  test('an adb that cannot be run throws', () {
    setAdbPath('${temp.path}${Platform.pathSeparator}missing.exe');
    expect(() => readDisplayMetrics('USB01'), throwsA(isA<NativeJsonError>()));
  });
}
