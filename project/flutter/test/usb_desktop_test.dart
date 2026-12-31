import 'package:tabbridge/platform/updates.dart';
import 'package:tabbridge/platform/usb_session.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/usb_desktop.dart';

class TestSession extends Session {
  TestSession({super.setup});
  @override
  void change(VoidCallback update) {
    update();
    notifyListeners();
  }
}

void main() {
  test(
    'Pane suggestions match the two tablet layouts and follow the device',
    () {
      final s = TestSession()..device = '23073RPBFG';
      expect(s.paneWidths, [2256, 2352]);
      s.line('VIEWPORT 588 1920');
      s.line('VIEWPORT 572 1791');
      s.line('VIEWPORT 1184 1904');
      expect(s.paneWidths, [2256, 2352]);
      s.device = 'phone';
      s.line('VIEWPORT 1012 944');
      s.line('VIEWPORT 1012 1421');
      expect(s.paneWidths, [1008, 768]);
      s.line('VIEWPORT 0 1000');
      expect(s.paneWidths, [1008, 768]);
    },
  );

  test('A locked desktop shows as paused until video returns', () {
    final s = TestSession();
    s.line('STATS 1920 1080 60.0 4.0 8');
    s.line('PAUSED');
    expect(s.state, contains('Paused'));
    expect(s.resolution, isEmpty);
    s.line('STATS 1920 1080 60.0 4.0 8');
    expect(s.state, 'Streaming');
  });

  test('Legacy MttVDD preference cannot opt an upgrade into driver setup', () {
    final s = TestSession(setup: true);
    s.restorePreferences({'useMtt': true, 'safeArea': true, 'height': 720});
    expect(s.safeArea, isTrue);
    expect(s.height, 720);
    expect(s.useMtt, isFalse);
    s.dashboard();
    expect(s.requestMtt, isFalse);
    s.useMtt = true;
    expect(s.requestMtt, isTrue);
    s.line('FALLBACK Amyuni');
    expect(s.useMtt, isFalse);
    s.useMtt = true;
    s.extend = false;
    expect(s.requestMtt, isFalse);
    s.extend = true;
    s.setup = true;
    expect(s.requestMtt, isFalse);
  });

  // The test font draws wide squares, so layouts need the real fonts.
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'Segoe UI': 'C:/Windows/Fonts/segoeui.ttf',
      'MaterialIcons':
          '.fvm/flutter_sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final font = FontLoader(entry.key)
        ..addFont(
          File(
            entry.value,
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      await font.load();
    }
  });
  testWidgets('Dashboard modes, touch, settings and metrics', (tester) async {
    tester.view.physicalSize = const Size(980, 650);
    tester.view.devicePixelRatio = 1;
    final s = TestSession()..device = 'Pixel 8 Pro';
    await tester.pumpWidget(Desktop(s));
    await tester.pumpAndSettle();
    if (const bool.fromEnvironment('PREVIEW')) {
      await expectLater(
        find.byType(Scaffold).first,
        matchesGoldenFile('../build/dashboard.png'),
      );
    }
    await tester.tap(find.text('Mirror'));
    await tester.pumpAndSettle();
    expect(s.extend, false);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    await tester.tap(find.text('30 FPS'));
    await tester.tap(find.text('720p'));
    await tester.pumpAndSettle();
    expect([s.fps, s.height], [30, 720]);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Start with Windows'), findsOneWidget);
    expect(s.safeArea, isFalse);
    await tester.tap(find.text('Safe area'));
    await tester.pumpAndSettle();
    expect(s.safeArea, isTrue);
    await tester.tap(find.text('Safe area'));
    await tester.pumpAndSettle();
    expect(s.safeArea, isFalse);
    expect(s.clipboard, isTrue);
    await tester.tap(find.text('Share copied text'));
    await tester.pumpAndSettle();
    expect(s.clipboard, isFalse);
    expect(s.scale, 'match');
    await tester.tap(find.text('Match main display').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('125%').last);
    await tester.pumpAndSettle();
    expect(s.scale, '125');
    final beta = find.text('More split-screen ratios (beta)');
    await tester.ensureVisible(beta);
    await tester.tap(beta);
    await tester.pumpAndSettle();
    expect(s.useMtt, isTrue);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    s.busy = true;
    s.line('STATS 1600 720 29.9 8.0 14');
    await tester.pumpAndSettle();
    expect(find.text('29.9'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Input only replaces video settings and reports control', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(980, 650);
    tester.view.devicePixelRatio = 1;
    final s = TestSession()..device = 'Pixel 8 Pro';
    await tester.pumpWidget(Desktop(s));
    await tester.tap(find.text('Input only'));
    await tester.pumpAndSettle();
    expect([s.input, s.extend, s.side], [true, false, 'right']);
    expect(find.text('Resolution'), findsNothing);
    expect(find.text('Live performance'), findsNothing);
    await tester.tap(find.text('Left of PC'));
    await tester.pumpAndSettle();
    expect(s.side, 'left');
    if (const bool.fromEnvironment('PREVIEW')) {
      await expectLater(
        find.byType(Scaffold).first,
        matchesGoldenFile('../build/input.png'),
      );
    }
    s.busy = true;
    s.line('INPUT PHONE');
    await tester.pumpAndSettle();
    expect(find.text('Controlling your phone'), findsOneWidget);
    s.line('INPUT WINDOWS');
    expect(s.onPhone, isFalse);
    s.busy = false;
    s.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extend'));
    await tester.pumpAndSettle();
    expect([s.input, s.extend], [false, true]);
    expect(tester.takeException(), isNull);
  });

  test('Input only preference survives a restart', () {
    final s = TestSession();
    s.restorePreferences({'input': true, 'extend': true, 'side': 'left'});
    expect([s.input, s.extend, s.side], [true, false, 'left']);
    s.restorePreferences({'extend': false, 'side': 'top'});
    expect([s.input, s.extend, s.side], [false, false, 'right']);
  });

  testWidgets('Setup with no phone and after verification', (tester) async {
    tester.view.physicalSize = const Size(820, 590);
    tester.view.devicePixelRatio = 1;
    final s = TestSession(setup: true)
      ..hint = 'Connect with a data cable and enable USB debugging.';
    await tester.pumpWidget(Desktop(s));
    await tester.pumpAndSettle();
    if (const bool.fromEnvironment('PREVIEW')) {
      await expectLater(
        find.byType(Scaffold).first,
        matchesGoldenFile('../build/setup.png'),
      );
    }
    expect(find.text('Connect later'), findsOneWidget);
    s.line('DRIVER');
    expect(s.stage, 3);
    s.done = true;
    s.stage = 4;
    s.refresh();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for a phone'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Share and Update fit the smallest window', (tester) async {
    tester.view.physicalSize = const Size(820, 610);
    tester.view.devicePixelRatio = 1;
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    final s = TestSession()..device = 'A phone with a very long model name 5G';
    final u = Updates();
    await tester.pumpWidget(Desktop(s, updates: u));
    await tester.pumpAndSettle();
    expect(find.text('Update'), findsOneWidget);
    u.latest = '99.10.10';
    u.phase = UpdatePhase.available;
    s.refresh();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Share'));
    if (const bool.fromEnvironment('PREVIEW')) {
      await tester.pump();
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/thumbnail.png'),
          tester.element(find.text('Share TabBridge')),
        ),
      );
    }
    await tester.pumpAndSettle();
    if (const bool.fromEnvironment('PREVIEW')) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../build/share.png'),
      );
    }
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(copied, [shareUrl]);
    expect(shareMessage, endsWith(shareUrl));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Update to v99.10.10'));
    await tester.pumpAndSettle();
    expect(find.text('Update now'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    u.error = 'The download failed. Try again.';
    await tester.tap(find.text('Update to v99.10.10'));
    await tester.pumpAndSettle();
    expect(find.text('The download failed. Try again.'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
    if (const bool.fromEnvironment('PREVIEW')) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../build/update.png'),
      );
    }
    expect(tester.takeException(), isNull);
  });
}
