// FE-06 done-when: renders; contains no monitor-arrangement controls.
//
// R-16 and BRD §13: Windows Display Settings owns arrangement. The second
// half of the done-when is the real one, so most of this file is about what
// must *not* be here.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/features/settings/settings_screen.dart';

Future<void> _pump(WidgetTester tester) => tester.pumpWidget(
  const MaterialApp(home: Scaffold(body: SettingsScreen())),
);

String _source() => File(
  [
    'lib',
    'features',
    'settings',
    'settings_screen.dart',
  ].join(Platform.pathSeparator),
).readAsStringSync();

void main() {
  group('it renders', () {
    testWidgets('shows a section per area of the product', (tester) async {
      await _pump(tester);

      expect(find.text('Second screen'), findsOneWidget);
      expect(find.text('Mouse and keyboard'), findsOneWidget);
      expect(find.text('Devices'), findsOneWidget);
    });

    testWidgets('names the gate for anything not built yet', (tester) async {
      // An empty section should read as scheduled, not forgotten.
      await _pump(tester);

      expect(find.textContaining('D-09'), findsOneWidget);
      expect(find.textContaining('D-10'), findsOneWidget);
      expect(find.textContaining('BE-11'), findsOneWidget);
    });

    testWidgets('tells the user where arrangement lives', (tester) async {
      await _pump(tester);

      expect(find.textContaining('Windows Display Settings'), findsOneWidget);
    });
  });

  group('R-16 — no arrangement controls', () {
    testWidgets('renders no control that sets position or mode', (
      tester,
    ) async {
      await _pump(tester);

      // Only text and the informational card: nothing interactive that could
      // set arrangement, orientation or which display is main.
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(Radio<Object?>), findsNothing);
      expect(find.byType(Slider), findsNothing);
      expect(find.byType(DropdownButton<Object?>), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
    });

    testWidgets('never offers the words Windows owns', (tester) async {
      await _pump(tester);

      final rendered = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join(' ')
          .toLowerCase();

      // "extends or mirrors" appears in the pointer to Windows, so this
      // checks for the control words, not every mention of the concept.
      for (final phrase in <String>[
        'make this my main display',
        'set as main',
        'rotate',
        'portrait',
        'landscape',
      ]) {
        expect(rendered, isNot(contains(phrase)), reason: phrase);
      }
    });

    test('the source declares no arrangement state', () {
      // Structural, so the rule survives someone fleshing this shell out:
      // arrangement cannot be stored here even behind an unfinished control.
      //
      // Comments are stripped first: the prose explains what R-16 keeps out,
      // so scanning it would match the very words it exists to rule out.
      final source = _source()
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');

      for (final forbidden in <String>[
        'setState',
        'orientation',
        'rotation',
        'isPrimary',
        'mainDisplay',
      ]) {
        expect(
          source,
          isNot(contains(forbidden)),
          reason:
              '$forbidden suggests TabBridge is taking over something '
              'R-16 leaves to Windows Display Settings',
        );
      }
    });
  });
}
