// BE-04 — replay adb shell output for open, denied and unknown.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/probe_bridge.dart';

late Directory _temp;

/// A stand-in adb whose `shell` prints [lines].
String _fakeAdb(String name, List<String> lines) {
  final path = '${_temp.path}${Platform.pathSeparator}$name.cmd';
  File(path).writeAsStringSync(
    '@echo off\r\n'
    '${lines.map((l) => 'echo $l').join('\r\n')}\r\n',
  );
  return path;
}

void main() {
  setUpAll(() {
    _temp = Directory.systemTemp.createTempSync('tabbridge_be04_');
  });

  tearDownAll(() {
    setAdbPath(null);
    _temp.deleteSync(recursive: true);
  });

  group('R-01 — denial is an answer', () {
    test('a policy denial is DENIED_POLICY, not an exception', () {
      setAdbPath(
        _fakeAdb('denied', <String>[
          '/system/bin/sh: can\'t create /dev/uhid: Permission denied',
          'TB_UHID_DENIED',
        ]),
      );

      late UhidCapability result;
      expect(() => result = probeUhid('ANY-SERIAL'), returnsNormally);
      expect(result, UhidCapability.deniedPolicy);
    });

    test('an open is AVAILABLE', () {
      setAdbPath(_fakeAdb('opened', <String>['TB_UHID_OPEN']));
      expect(probeUhid('ANY-SERIAL'), UhidCapability.available);
    });

    test('adb talking about itself is not a verdict', () {
      setAdbPath(
        _fakeAdb('adb_error', <String>["error: device 'X' not found"]),
      );
      expect(probeUhid('ANY-SERIAL'), UhidCapability.unknown);
    });

    test('an adb that cannot be run is an error', () {
      setAdbPath('${_temp.path}${Platform.pathSeparator}missing.exe');
      expect(() => probeUhid('ANY-SERIAL'), throwsA(isA<DeviceBridgeError>()));
    });
  });
}
