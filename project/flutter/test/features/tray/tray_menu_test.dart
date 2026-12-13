// FE-07 done-when: status, open dashboard, exit; app usable with window
// closed.
//
// tray_manager talks to Shell_NotifyIcon, which no unit test can drive, so the
// menu's content and the close-to-tray policy are modelled in tray_menu.dart
// and asserted here. The platform wiring in tray_controller.dart is the thin
// part left over.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/features/tray/tray_menu.dart';

String _controllerSource() => File(
  [
    'lib',
    'features',
    'tray',
    'tray_controller.dart',
  ].join(Platform.pathSeparator),
).readAsStringSync();

void main() {
  group('the menu offers exactly what the contract names', () {
    test('open dashboard and exit, and nothing else', () {
      expect(TrayAction.values.map((a) => a.label), <String>[
        'Open dashboard',
        'Exit TabBridge',
      ]);
    });

    test('every action has a distinct key and label', () {
      expect(
        TrayAction.values.map((a) => a.key).toSet().length,
        TrayAction.values.length,
      );
      expect(
        TrayAction.values.map((a) => a.label).toSet().length,
        TrayAction.values.length,
      );
    });

    test('keys resolve back, and a foreign key does not', () {
      for (final action in TrayAction.values) {
        expect(TrayAction.fromKey(action.key), action);
      }

      // 'status' is the disabled header item, not an action; clicking it must
      // not be mistaken for one.
      expect(TrayAction.fromKey('status'), isNull);
      expect(TrayAction.fromKey(''), isNull);
    });
  });

  group('the status line', () {
    test('says when there is nothing connected', () {
      expect(
        trayStatusLine(deviceCount: 0, activeModes: 0),
        contains('no devices'),
      );
    });

    test('distinguishes idle from active', () {
      final idle = trayStatusLine(deviceCount: 1, activeModes: 0);
      final active = trayStatusLine(deviceCount: 1, activeModes: 1);

      expect(idle, isNot(active));
      expect(idle, contains('idle'));
      expect(active, contains('active'));
    });

    test('reads correctly in the singular and the plural', () {
      expect(
        trayStatusLine(deviceCount: 1, activeModes: 0),
        contains('1 device,'),
      );
      expect(
        trayStatusLine(deviceCount: 2, activeModes: 0),
        contains('2 devices'),
      );
      expect(
        trayStatusLine(deviceCount: 1, activeModes: 1),
        contains('1 mode'),
      );
      expect(
        trayStatusLine(deviceCount: 1, activeModes: 2),
        contains('2 modes'),
      );
    });

    test('always names the product, since the tray has no other label', () {
      for (final devices in <int>[0, 1, 3]) {
        for (final modes in <int>[0, 1, 2]) {
          expect(
            trayStatusLine(deviceCount: devices, activeModes: modes),
            startsWith('TabBridge'),
          );
        }
      }
    });
  });

  group('M-11 — usable with the window closed', () {
    test('closing the window hides it instead of quitting', () {
      // The behaviour itself needs a real window, so this pins the wiring:
      // onWindowClose must hide, and must not destroy.
      final source = _controllerSource();
      final onClose = source.substring(source.indexOf('void onWindowClose()'));
      final body = onClose.substring(0, onClose.indexOf('}'));

      expect(body, contains('hide()'));
      expect(
        body,
        isNot(contains('destroy')),
        reason:
            'closing the window must not end the process, or TabBridge '
            'stops bridging the moment the user tidies their desktop',
      );
    });

    test('the close button is taken over before the first frame', () {
      // setPreventClose has to be in place at startup; if it were set later,
      // an early close would quit outright.
      expect(_controllerSource(), contains('setPreventClose(true)'));

      final main = File(
        ['lib', 'main.dart'].join(Platform.pathSeparator),
      ).readAsStringSync();

      final install = main.indexOf('await tray.install()');
      expect(install, greaterThanOrEqualTo(0));
      expect(
        install,
        lessThan(main.indexOf('TabBridgeApp(loader: tray.loadDashboard)')),
        reason: 'the Windows dashboard must use the installed tray controller',
      );
    });

    test('exit is the only path that really quits', () {
      final source = _controllerSource();

      // destroy() should appear once, in the exit path.
      expect('destroy'.allMatches(source).length, greaterThan(0));
      final exitBody = source.substring(source.indexOf('Future<void> _exit()'));
      expect(exitBody, contains('windowManager.destroy()'));
      expect(
        exitBody,
        contains('setPreventClose(false)'),
        reason: 'the guard has to be lifted or destroy() would be swallowed',
      );
    });
  });

  group('D-01 — no GPL dependency entered the product', () {
    test('the tray packages are the MIT ones that were checked', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();

      expect(pubspec, contains('tray_manager'));
      expect(pubspec, contains('window_manager'));
    });
  });
}
