// FE-01 done-when: builds; no hardcoded colors or raw TextStyle.
//
// Replaces the scaffold's counter smoke test, which tested a demo widget that
// no longer exists.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/app/app.dart';
import 'package:tabbridge/app/app_shell.dart';

void main() {
  group('the app shell', () {
    testWidgets('builds and shows every section', (tester) async {
      await tester.pumpWidget(const TabBridgeApp());

      for (final section in AppSection.values) {
        expect(
          find.text(section.label),
          findsWidgets,
          reason: '${section.label} is missing from the rail',
        );
      }
    });

    testWidgets('starts on devices', (tester) async {
      await tester.pumpWidget(const TabBridgeApp());

      // FE-02 replaced the placeholder; with no list supplied yet it shows
      // the empty state rather than nothing at all.
      expect(find.text('No devices'), findsOneWidget);
      expect(find.text('Coming with FE-06'), findsNothing);
    });

    testWidgets('navigates between sections', (tester) async {
      await tester.pumpWidget(const TabBridgeApp());

      await tester.tap(find.byIcon(AppSection.settings.icon));
      await tester.pumpAndSettle();

      expect(find.text('Coming with FE-06'), findsOneWidget);
      expect(find.text('No devices'), findsNothing);
    });

    testWidgets('renders in dark mode too', (tester) async {
      // The palette is generated from one seed, so dark mode must work
      // without a second set of colours being maintained by hand.
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const TabBridgeApp());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(AppShell), findsOneWidget);
    });
  });
}
