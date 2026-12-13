// FE-01 done-when: builds; no hardcoded colors or raw TextStyle.
//
// Replaces the scaffold's counter smoke test, which tested a demo widget that
// no longer exists.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/app/app.dart';
import 'package:tabbridge/app/app_shell.dart';
import 'package:tabbridge/features/devices/dashboard_source.dart';

/// No device layer: these tests are about the frame, not the data.
Future<DashboardSnapshot> _noDevices(DashboardSnapshot _) async =>
    DashboardSnapshot.empty;

void main() {
  group('the app shell', () {
    testWidgets('builds and shows every section', (tester) async {
      await tester.pumpWidget(const TabBridgeApp(loader: _noDevices));

      for (final section in AppSection.values) {
        expect(
          find.text(section.label),
          findsWidgets,
          reason: '${section.label} is missing from the rail',
        );
      }
    });

    testWidgets('starts on devices', (tester) async {
      await tester.pumpWidget(const TabBridgeApp(loader: _noDevices));

      // With no device attached the pane shows its empty state rather than
      // nothing at all.
      expect(find.text('No devices'), findsOneWidget);
      expect(find.text('Second screen'), findsNothing);
    });

    testWidgets('navigates between sections', (tester) async {
      await tester.pumpWidget(const TabBridgeApp(loader: _noDevices));

      await tester.tap(find.byIcon(AppSection.settings.icon));
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsWidgets);
      expect(find.text('No devices'), findsNothing);
    });

    testWidgets('one dashboard keeps polling while Settings is open', (
      tester,
    ) async {
      var polls = 0;
      await tester.pumpWidget(
        TabBridgeApp(
          loader: (previous) async {
            polls++;
            return previous;
          },
        ),
      );
      expect(polls, 1);
      await tester.tap(find.byIcon(AppSection.settings.icon));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(polls, 2);
      await tester.tap(find.byIcon(AppSection.devices.icon));
      await tester.pumpAndSettle();
      expect(polls, 2, reason: 'Going back must reuse the existing poller.');
    });

    testWidgets('renders in dark mode too', (tester) async {
      // The palette is generated from one seed, so dark mode must work
      // without a second set of colours being maintained by hand.
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const TabBridgeApp(loader: _noDevices));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AppShell), findsOneWidget);
    });
  });
}
