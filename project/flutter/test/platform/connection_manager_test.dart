// INT-01 — the native connection manager's event sources.
//
// A stand-in adb plays the states that cannot be produced on the bench
// without touching a device, including a session lost with the cable still
// attached. The real device is live_device_test.dart's.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/domain/connection/connection_state.dart';
import 'package:tabbridge/domain/connection/reachability.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/platform/connection_bridge.dart';
import 'package:tabbridge/platform/device_bridge.dart';
import 'package:tabbridge/platform/native_json.dart';

late Directory _temp;

String get _sep => Platform.pathSeparator;

/// What the stand-in prints for `adb devices`; every other command prints
/// nothing, so capability probes find no verdict.
void _stage(List<String> devices) {
  File('${_temp.path}${_sep}devices.txt').writeAsStringSync(
    'List of devices attached\r\n${devices.map((d) => '$d\r\n').join()}',
  );
}

DeviceConnection _only(String serial) =>
    refreshConnections().firstWhere((c) => c.serial == serial);

void main() {
  setUpAll(() {
    _temp = Directory.systemTemp.createTempSync('tabbridge_int01_');
    final fake = '${_temp.path}${_sep}fake-adb.cmd';
    File(fake).writeAsStringSync(
      '@echo off\r\n'
      'if "%~1"=="devices" type "%~dp0devices.txt"\r\n',
    );
    _stage(<String>[]);
    setAdbPath(fake);
  });

  tearDownAll(() {
    setAdbPath(null);
    _temp.deleteSync(recursive: true);
  });

  test('an authorised USB attach ends at USB in one pass (D-12)', () {
    _stage(<String>['LIVE1\tdevice']);
    final c = _only('LIVE1');

    expect(c.state.transport, TransportSession.usb);
    expect(c.state.reachability, Reachability.usbPresent);
    expect(c.state.authorisation, Authorisation.authUsb);
    expect(c.recovery, Recovery.auto);
  });

  for (final (adbState, expectedAuth) in const [
    ('offline', Authorisation.authUsb),
    ('unauthorized', Authorisation.unauthorised),
  ]) {
    test('USB goes $adbState and recovers without replugging', () {
      const serial = 'CABLED1';
      _stage(['$serial\tdevice']);
      expect(_only(serial).state.transport, TransportSession.usb);

      _stage(['$serial\t$adbState']);
      final lost = _only(serial);
      expect(lost.state.transport, TransportSession.failed);
      expect(lost.state.reachability, Reachability.usbPresent);
      expect(lost.state.authorisation, expectedAuth);
      expect(lost.recovery, Recovery.needsUser);
      expect(_only(serial), lost, reason: 'unchanged on another poll');

      _stage(['$serial\tdevice']);
      final restored = _only(serial);
      expect(restored.state.transport, TransportSession.usb);
      expect(restored.state.reachability, Reachability.usbPresent);
      expect(restored.state.authorisation, Authorisation.authUsb);
      expect(restored.recovery, Recovery.auto);
    });
  }

  test('an unauthorised attach fails the attempt and needs the user', () {
    _stage(<String>['UNAUTH1\tunauthorized']);
    final c = _only('UNAUTH1');

    expect(c.state.transport, TransportSession.failed);
    expect(c.state.authorisation, Authorisation.unauthorised);
    expect(c.recovery, Recovery.needsUser);
  });

  test('accepting the key afterwards brings it to USB', () {
    _stage(<String>['UNAUTH1\tunauthorized']);
    expect(_only('UNAUTH1').state.transport, TransportSession.failed);

    _stage(<String>['UNAUTH1\tdevice']);
    final c = _only('UNAUTH1');

    expect(c.state.transport, TransportSession.usb);
    expect(c.state.authorisation, Authorisation.authUsb);
  });

  test('unplugged, it stays authorised but unreachable (R-07)', () {
    _stage(<String>['UNAUTH1\tdevice']);
    expect(_only('UNAUTH1').state.transport, TransportSession.usb);

    _stage(<String>[]);
    final c = _only('UNAUTH1');

    expect(c.state.transport, TransportSession.none);
    expect(c.state.reachability, Reachability.unreachable);
    expect(c.state.isAuthorisedButUnreachable, isTrue);
  });

  test('replugged, it is live again', () {
    _stage(<String>['UNAUTH1\tdevice']);
    expect(_only('UNAUTH1').state.transport, TransportSession.usb);
    _stage(<String>[]);
    expect(_only('UNAUTH1').state.transport, TransportSession.none);

    _stage(<String>['UNAUTH1\tdevice']);
    expect(_only('UNAUTH1').state.transport, TransportSession.usb);
  });

  test('a Wi-Fi connection is WIFI with no USB attempt', () {
    _stage(<String>['192.168.1.9:5555\tdevice']);
    final c = _only('192.168.1.9:5555');

    expect(c.state.transport, TransportSession.wifi);
    expect(c.state.authorisation, Authorisation.authWifi);
  });

  test('an adb that cannot be run is an error and changes nothing', () {
    _stage(<String>['UNAUTH1\tdevice']);
    final before = refreshConnections();

    setAdbPath(r'C:\nonexistent\tabbridge\adb.exe');
    expect(refreshConnections, throwsA(isA<NativeJsonError>()));
    setAdbPath('${_temp.path}${_sep}fake-adb.cmd');

    expect(refreshConnections().length, before.length);
  });
}
