import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/platform/usb_session.dart';
import 'package:tabbridge/usb_desktop.dart';

// Opt in only on a test PC with one unlocked and authorized USB device.
class LiveSession extends Session {
  LiveSession(String path) : super(installDirectory: path, setup: true);
  @override
  void change(VoidCallback update) {
    update();
    notifyListeners();
  }
}

void main() {
  final home = Platform.environment['TABBRIDGE_TEST_HOME'];
  if (home == null) {
    test(
      'USB hardware session',
      () {},
      skip: 'Set TABBRIDGE_TEST_HOME to run with a phone.',
    );
    return;
  }
  testWidgets(
    'Installed sender and real USB phone',
    (tester) async {
      tester.view.physicalSize = const Size(990, 690);
      tester.view.devicePixelRatio = 1;
      final s = LiveSession(home);
      await tester.pumpWidget(Desktop(s));
      await tester.runAsync(() async {
        await s.probe();
        debugPrint(
          'Setup ${s.device} done=${s.done} busy=${s.occupied} ${s.error}',
        );
      });
      await tester.pumpAndSettle();
      expect(s.done, isTrue);
      expect(s.occupied, isFalse);
      await tester.tap(find.text('Open dashboard'));
      await tester.pumpAndSettle();
      Future<void> button(String title, bool start) async {
        final action = tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text(title),
                matching: find.bySubtype<FilledButton>(),
              ),
            )
            .onPressed;
        expect(action, isNotNull);
        await tester.runAsync(() async {
          action!();
          for (int i = 0; i < 100; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 150));
            if (!s.busy || (start && s.rate != '–')) break;
          }
          debugPrint(
            '$title ${s.state} ${s.resolution} ${s.rate} fps ${s.speed} Mbps ${s.latency} ms ${s.error}',
          );
        });
        await tester.pump();
      }

      try {
        for (final mode in [
          'high',
          'low',
          if (Platform.environment['TABBRIDGE_TEST_MIRROR'] == '1') 'mirror',
        ]) {
          final low = mode != 'high';
          if (mode == 'mirror') {
            await tester.tap(find.text('Mirror'));
            await tester.pumpAndSettle();
          } else if (low) {
            for (final title in ['720p', '30 FPS']) {
              await tester.tap(find.text(title));
              await tester.pumpAndSettle();
            }
            await tester.tap(find.byType(Switch));
            await tester.pumpAndSettle();
          }
          await button('Connect', true);
          expect(s.state, 'Streaming', reason: s.error);
          expect(s.resolution, contains(low ? '720' : '1080'));
          if (mode == 'high' &&
              Platform.environment['TABBRIDGE_TEST_AREA'] == '1') {
            await tester.tap(find.byTooltip('Settings'));
            await tester.pumpAndSettle();
            for (final enabled in [false, true, false]) {
              if (s.safeArea != enabled) {
                await tester.tap(find.text('Safe area'));
                await tester.pumpAndSettle();
              }
              await tester.runAsync(() async {
                await Future<void>.delayed(const Duration(milliseconds: 800));
                final output = await Process.run('$home/engine/adb.exe', [
                  '-d',
                  'shell',
                  'dumpsys activity top | grep -F "com.tabbridge.usbviewer.ViewerActivity" | tail -4',
                ]);
                debugPrint('Safe area $enabled ${output.stdout}');
                expect(output.stdout, contains('ViewerActivity'));
                expect(s.state, 'Streaming');
              });
            }
            await tester.tap(find.text('Done'));
            await tester.pumpAndSettle();
          }

          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(seconds: 4));
            debugPrint(
              'Sample ${s.resolution} ${s.rate} fps ${s.speed} Mbps ${s.latency} ms',
            );
          });
          await tester.pump();
          expect(find.text(s.rate), findsOneWidget);
          expect(double.parse(s.rate), closeTo(low ? 30 : 60, 7));
          await button('Disconnect', false);
          expect(s.busy, isFalse);
          expect(s.error, isEmpty);
          await tester.runAsync(() async {
            final displays = await Process.run('$home/engine/TabBridge.exe', [
              '--list-displays',
            ]);
            final tunnels = await Process.run('$home/engine/adb.exe', [
              'forward',
              '--list',
            ]);
            expect(displays.exitCode, 0);
            expect(tunnels.exitCode, 0);
            expect(displays.stdout, isNot(contains(' extended ')));
            expect(tunnels.stdout, isNot(contains('localabstract:tabbridge_')));
            debugPrint('$mode cleanup verified');
          });
          await tester.pumpAndSettle();
        }
      } finally {
        if (s.busy) await tester.runAsync(s.stop);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
