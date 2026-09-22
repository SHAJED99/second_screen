// BE-11 done-when: installs an arbitrary test APK, reports version, removes
// it.
//
// Run on every attached device, over USB and over Wi-Fi. The test APK is this
// app's own arm64 release build — the renderer APK does not exist yet (D-09),
// and any APK proves the install path. Every device is left as it was found:
// the test refuses to run on a device that already has the package, so it can
// never remove something it did not install.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/platform/apk_bridge.dart';
import 'package:tabbridge/platform/device_bridge.dart';

/// The copy fetch-adb.ps1 places, relative to project/flutter.
final String _vendorAdb = [
  '..',
  'packaging',
  'adb',
  'vendor',
  'adb.exe',
].join(Platform.pathSeparator);

final File _testApk = File(
  [
    'build',
    'app',
    'outputs',
    'flutter-apk',
    'app-release.apk',
  ].join(Platform.pathSeparator),
);

/// The test APK's applicationId and pubspec version.
const String _package = 'com.tabbridge.tabbridge';
const ApkVersion _expected = (versionName: '1.0.0', versionCode: 1);

void main() {
  setUpAll(() {
    expect(
      File(_vendorAdb).existsSync(),
      isTrue,
      reason: r'run project\packaging\adb\fetch-adb.ps1 first (ADB-BIN)',
    );
    expect(
      _testApk.existsSync(),
      isTrue,
      reason:
          'BE-11 needs a test APK: from project/flutter run '
          'fvm flutter build apk --release --target-platform android-arm64',
    );
    setAdbPath(_vendorAdb);
  });

  tearDownAll(() => setAdbPath(null));

  group('R-08 / R-09 — real hardware', () {
    test('install, report the version, remove — on every device', () {
      final devices = listDevices();
      expect(devices, isNotEmpty, reason: 'attach a device and re-run');

      for (final device in devices) {
        final serial = device.serial;
        expect(
          installedApkVersion(serial, _package),
          isNull,
          reason:
              '$serial already has $_package; refusing to touch an install '
              'this test did not make',
        );

        final installed = installApk(serial, _testApk.absolute.path);
        try {
          // An on-device prompt (Play Protect, MIUI's USB-install check) holds
          // the install until someone answers it, and the bounded runner then
          // reports a failure. The reason is what needs seeing, so it is the
          // assertion — not the clean-up that follows it.
          expect(
            installed,
            const ApkInstalled(),
            reason: '$serial: $installed',
          );
          expect(
            installedApkVersion(serial, _package),
            _expected,
            reason: serial,
          );
        } finally {
          if (installedApkVersion(serial, _package) != null) {
            expect(removeApk(serial, _package), isTrue, reason: serial);
          }
        }

        expect(installedApkVersion(serial, _package), isNull, reason: serial);
      }
    });

    test('removing what is not installed is false, not an error', () {
      final serial = listDevices().first.serial;
      expect(removeApk(serial, _package), isFalse);
    });

    test('a refused install is a reason, not an exception', () {
      final serial = listDevices().first.serial;
      final result = installApk(serial, r'C:\nonexistent\tabbridge\x.apk');

      expect(result, isA<ApkInstallFailed>());
      expect((result as ApkInstallFailed).reason, isNotEmpty);
    });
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
      setAdbPath(r'C:\nonexistent\tabbridge\adb.exe');
      expect(() => installApk('ANY', 'x.apk'), throwsA(isA<Exception>()));
      expect(
        () => removeApk('ANY', _package),
        throwsA(isA<DeviceBridgeError>()),
      );
      setAdbPath(_vendorAdb);
    });

    test(
      'a wedged adb is cut off at the bound, pipe held open or not',
      () {
        // Installs get a long bound, so every adb call must really honour one.
        // A child that never exits and keeps the pipe open is the case a
        // read-to-EOF runner could not bound.
        final temp = Directory.systemTemp.createTempSync('tabbridge_be11_');
        final wedged = '${temp.path}${Platform.pathSeparator}wedged.cmd';
        File(wedged).writeAsStringSync('@ping -n 60 127.0.0.1 >nul\r\n');
        setAdbPath(wedged);

        final stopwatch = Stopwatch()..start();
        final devices = listDevices();
        stopwatch.stop();
        setAdbPath(_vendorAdb);

        expect(devices, isEmpty);
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 30)));
        expect(
          stopwatch.elapsed,
          greaterThanOrEqualTo(const Duration(seconds: 14)),
          reason: 'returned before the bound — the child was not wedged',
        );
        temp.deleteSync(recursive: true);
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );
  });
}
