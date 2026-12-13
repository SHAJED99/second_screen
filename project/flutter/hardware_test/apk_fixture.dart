import 'dart:convert';
import 'dart:io';

import 'package:tabbridge/platform/apk_bridge.dart';

// The instrumentation APK has its own application ID and no user data.
const fixturePackage = 'com.tabbridge.tabbridge.test';
const _filename = 'app-debug-androidTest.apk';
const ApkVersion _expected = (versionName: '1.0.0', versionCode: 1);

/// The only live install/remove sequence in the suite. Fail closed if we
/// cannot establish ownership. Never clean up after a failed install.
void exerciseApkFixture(String serial, Directory output) {
  final metadata = File('${output.path}/output-metadata.json');
  final build = jsonDecode(metadata.readAsStringSync()) as Map<String, dynamic>;
  final apk = File('${output.path}/$_filename');
  if (build['applicationId'] != fixturePackage ||
      build['variantName'] != 'debugAndroidTest' ||
      build['elements'].single['outputFile'] != _filename ||
      !apk.existsSync()) {
    throw StateError(
      'Expected the dedicated Android test APK in ${output.path}',
    );
  }
  if (installedApkVersion(serial, fixturePackage) != null) {
    throw StateError('$serial already has $fixturePackage. Leaving it alone.');
  }

  final result = installApk(serial, apk.absolute.path);
  if (result is! ApkInstalled) {
    throw StateError('Test APK installation failed on $serial. $result');
  }
  final version = installedApkVersion(serial, fixturePackage);
  if (version != _expected) {
    throw StateError('Unexpected test APK version on $serial. $version');
  }
  if (!removeApk(serial, fixturePackage) ||
      installedApkVersion(serial, fixturePackage) != null) {
    throw StateError(
      'Could not confirm removal of $fixturePackage on $serial.',
    );
  }
}
