// BE-11 changes one explicitly selected test device, never the whole bench.
@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/platform/device_bridge.dart';

import 'apk_fixture.dart';
import 'hardware_adb.dart';

void main() {
  const serial = String.fromEnvironment('TABBRIDGE_APK_TEST_SERIAL');
  if (serial.isEmpty) {
    test(
      'APK installation requires an explicit test device',
      () {},
      skip: 'Set --dart-define=TABBRIDGE_APK_TEST_SERIAL=<serial> to opt in.',
    );
    return;
  }

  useHardwareAdb();
  test(
    'install, verify and remove only the dedicated test APK',
    () {
      // This reads the adb listing without probing any other phone.
      expect(
        readAuthorisation(serial),
        anyOf(Authorisation.authUsb, Authorisation.authWifi),
        reason: 'The selected device must be connected and authorised.',
      );
      final output = Directory('build/app/outputs/apk/androidTest/debug');
      expect(
        File('${output.path}/output-metadata.json').existsSync(),
        isTrue,
        reason: 'Build :app:assembleDebugAndroidTest first.',
      );
      exerciseApkFixture(serial, output);
    },
    timeout: const Timeout(Duration(minutes: 7)),
  );
}
