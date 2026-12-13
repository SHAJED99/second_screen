// BE-11 — simulate installs and removals without opening a real device.
@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/platform/apk_bridge.dart';
import 'package:tabbridge/platform/device_bridge.dart';

import '../../hardware_test/apk_fixture.dart';

const _serial = 'FAKE1';
const _filename = 'app-debug-androidTest.apk';

// Log the selected device, operation and package. A marker stands in for the
// installed package, and an optional refusal simulates a device-side prompt.
const _script = r'''
@echo off
echo %~2 %~3 %~4>>"%~dp0calls"
if exist "%~dp0removed" exit /b 0
if "%~3"=="install" (
  if exist "%~dp0refuse" (
    echo Failure [INSTALL_FAILED_USER_RESTRICTED: denied]
    exit /b 1
  )
  echo installed>"%~dp0installed"
  echo Success
)
if "%~4"=="pm" if exist "%~dp0installed" echo package:/test/base.apk
if "%~4"=="dumpsys" (
  if exist "%~dp0mismatch" (echo versionCode=2) else (echo versionCode=1 minSdk=24)
  echo versionName=1.0.0
)
if "%~3"=="uninstall" if exist "%~dp0installed" (
  echo removed>"%~dp0removed"
  echo Success
)
''';

void main() {
  late Directory temp;
  File local(String name) => File('${temp.path}/$name');
  void metadata(String package) =>
      local('output-metadata.json').writeAsStringSync(
        '{"applicationId":"$package","variantName":"debugAndroidTest",'
        '"elements":[{"outputFile":"$_filename"}]}',
      );

  setUp(() {
    temp = Directory.systemTemp.createTempSync('tabbridge_be11_');
    addTearDown(() {
      setAdbPath(null);
      temp.deleteSync(recursive: true);
    });
    final fake = local('adb.cmd')
      ..writeAsStringSync(_script.replaceAll('\n', '\r\n'));
    setAdbPath(fake.path);
    local(_filename).createSync();
    metadata(fixturePackage);
  });

  test('only a successful test install is removed on its selected device', () {
    exerciseApkFixture(_serial, temp);
    final calls = local('calls').readAsLinesSync();
    expect(calls, everyElement(startsWith('$_serial ')));
    expect(calls.where((line) => line.contains(' uninstall ')), [
      '$_serial uninstall $fixturePackage',
    ]);
    expect(local('removed').existsSync(), isTrue);
  });

  test('a production APK is rejected before reaching adb', () {
    metadata('com.tabbridge.tabbridge');
    expect(() => exerciseApkFixture(_serial, temp), throwsStateError);
    expect(local('calls').existsSync(), isFalse);
  });

  test('an existing install is never replaced or removed', () {
    local('installed').createSync();
    expect(() => exerciseApkFixture(_serial, temp), throwsStateError);
    expect(local('calls').readAsLinesSync(), everyElement(contains(' shell ')));
    expect(local('removed').existsSync(), isFalse);
  });

  test('a refused install reports its reason and never uninstalls', () {
    local('refuse').createSync();
    expect(
      () => exerciseApkFixture(_serial, temp),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('INSTALL_FAILED_USER_RESTRICTED'),
        ),
      ),
    );
    expect(local('calls').readAsStringSync(), isNot(contains('uninstall')));
  });

  test('an unverified version is left alone after an install', () {
    local('mismatch').createSync();
    expect(
      () => exerciseApkFixture(_serial, temp),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('Unexpected test APK version'),
        ),
      ),
    );
    expect(local('installed').existsSync(), isTrue);
    expect(local('calls').readAsStringSync(), isNot(contains('uninstall')));
  });

  test('removing an absent simulated package returns false', () {
    expect(removeApk(_serial, fixturePackage), isFalse);
  });

  group('boundaries', () {
    test('a package name cannot carry shell syntax to the device', () {
      expect(
        () => installedApkVersion('ANY', 'x; reboot'),
        throwsA(isA<Exception>()),
      );
      expect(
        () => removeApk('ANY', 'x && reboot'),
        throwsA(isA<DeviceBridgeError>()),
      );
    });

    test('an adb that cannot be run is an error', () {
      setAdbPath(local('missing.exe').path);
      expect(() => installApk('ANY', 'x.apk'), throwsA(isA<Exception>()));
      expect(
        () => removeApk('ANY', fixturePackage),
        throwsA(isA<DeviceBridgeError>()),
      );
    });

    test(
      'a wedged adb is cut off at the bound, pipe held open or not',
      () {
        // Installs get a long bound, so every adb call must really honour one.
        // A child that never exits and keeps the pipe open is the case a
        // read-to-EOF runner could not bound.
        final wedged = '${temp.path}${Platform.pathSeparator}wedged.cmd';
        File(wedged).writeAsStringSync('@ping -n 60 127.0.0.1 >nul\r\n');
        setAdbPath(wedged);

        final stopwatch = Stopwatch()..start();
        final devices = listDevices();
        stopwatch.stop();

        expect(devices, isEmpty);
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 30)));
        expect(
          stopwatch.elapsed,
          greaterThanOrEqualTo(const Duration(seconds: 14)),
          reason: 'returned before the bound — the child was not wedged',
        );
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });
}
