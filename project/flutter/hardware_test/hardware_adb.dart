import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/platform/device_bridge.dart';

/// The copy fetch-adb.ps1 places, relative to project/flutter.
final String vendorAdb = [
  '..',
  'packaging',
  'adb',
  'vendor',
  'adb.exe',
].join(Platform.pathSeparator);

/// Register before any setup that reads a device.
void useHardwareAdb() {
  setUpAll(() {
    expect(
      File(vendorAdb).existsSync(),
      isTrue,
      reason: r'run project\packaging\adb\fetch-adb.ps1 first (ADB-BIN)',
    );
    setAdbPath(vendorAdb);
  });
  tearDownAll(() => setAdbPath(null));
}
