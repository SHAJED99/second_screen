// BE-10 — replay staged adb devices and mDNS responses between polls.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/reachability.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/native_json.dart';
import 'package:tabbridge/platform/reachability_bridge.dart';

late Directory _temp;
late String _fakeAdb;

String get _sep => Platform.pathSeparator;

/// What the stand-in prints for `adb devices` and `adb mdns services`.
void _stage({List<String> devices = const [], List<String> mdns = const []}) {
  File('${_temp.path}${_sep}devices.txt').writeAsStringSync(
    'List of devices attached\r\n${devices.map((d) => '$d\r\n').join()}',
  );
  File('${_temp.path}${_sep}mdns.txt').writeAsStringSync(
    'List of discovered mdns services\r\n${mdns.map((m) => '$m\r\n').join()}',
  );
}

/// Polls until the watcher's snapshot is the staged one, so each test starts
/// from a known baseline whatever ran before it.
void _settle() {
  pollReachability();
  expect(pollReachability(), isEmpty);
}

void main() {
  setUpAll(() {
    _temp = Directory.systemTemp.createTempSync('tabbridge_be10_');
    _fakeAdb = '${_temp.path}${_sep}fake-adb.cmd';
    File(_fakeAdb).writeAsStringSync(
      '@echo off\r\n'
      'if "%~1"=="devices" type "%~dp0devices.txt"\r\n'
      'if "%~1"=="mdns" type "%~dp0mdns.txt"\r\n',
    );
  });

  tearDownAll(() {
    setAdbPath(null);
    _temp.deleteSync(recursive: true);
  });

  group('R-07 — events from adb output', () {
    setUp(() {
      setAdbPath(_fakeAdb);
      _stage();
      _settle();
    });

    test('USB attach → USB_PRESENT, authorised or not', () {
      _stage(devices: ['USB1\tunauthorized', 'USB2\tdevice']);

      expect(pollReachability(), <ReachabilityChange>[
        (serial: 'USB1', reachability: Reachability.usbPresent),
        (serial: 'USB2', reachability: Reachability.usbPresent),
      ]);
    });

    test('mDNS sighting → DISCOVERABLE, keyed as adb keys it', () {
      _stage(mdns: ['adb-P1-x\t_adb-tls-connect._tcp.\t192.168.1.5:37000']);

      expect(pollReachability(), <ReachabilityChange>[
        (
          serial: 'adb-P1-x._adb-tls-connect._tcp',
          reachability: Reachability.discoverable,
        ),
      ]);
    });

    test('a sighted device that connects becomes REACHABLE', () {
      const serial = 'adb-P1-x._adb-tls-connect._tcp';
      _stage(mdns: ['adb-P1-x\t_adb-tls-connect._tcp\t192.168.1.5:37000']);
      pollReachability();

      _stage(
        devices: ['$serial\tdevice'],
        mdns: ['adb-P1-x\t_adb-tls-connect._tcp\t192.168.1.5:37000'],
      );

      expect(pollReachability(), <ReachabilityChange>[
        (serial: serial, reachability: Reachability.reachable),
      ]);
    });

    test('nothing moved → no changes', () {
      _stage(devices: ['USB1\tdevice']);
      pollReachability();

      expect(pollReachability(), isEmpty);
    });

    test('detach → UNREACHABLE once, then forgotten', () {
      _stage(devices: ['USB1\tdevice']);
      pollReachability();

      _stage();
      expect(pollReachability(), <ReachabilityChange>[
        (serial: 'USB1', reachability: Reachability.unreachable),
      ]);
      expect(pollReachability(), isEmpty);
    });

    test('a wireless device that stops answering is no longer REACHABLE', () {
      _stage(devices: ['192.168.1.9:5555\tdevice']);
      pollReachability();

      _stage(devices: ['192.168.1.9:5555\toffline']);
      expect(pollReachability(), <ReachabilityChange>[
        (serial: '192.168.1.9:5555', reachability: Reachability.unreachable),
      ]);
    });

    test('services that are not adb are not sightings', () {
      _stage(mdns: ['printer\t_ipp._tcp\t192.168.1.7:631']);

      expect(pollReachability(), isEmpty);
    });

    test('a failed poll reports nothing gone', () {
      _stage(devices: ['USB1\tdevice']);
      pollReachability();

      setAdbPath('${_temp.path}${Platform.pathSeparator}missing.exe');
      expect(pollReachability, throwsA(isA<NativeJsonError>()));

      setAdbPath(_fakeAdb);
      expect(
        pollReachability(),
        isEmpty,
        reason: 'the failed poll must not have emptied the snapshot',
      );
    });
  });
}
