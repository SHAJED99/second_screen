// FE-05 done-when: shows only generated options; no width/height inputs;
// selecting does not apply (gated on D-09).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/resolution.dart';
import 'package:tabbridge/features/second_screen/resolution_dropdown.dart';

/// Shaped like real BE-12 output: descending, native first.
const _options = <Resolution>[
  Resolution(width: 1080, height: 2400),
  Resolution(width: 972, height: 2160),
  Resolution(width: 864, height: 1920),
  Resolution(width: 540, height: 1200),
];

Future<void> _pump(
  WidgetTester tester, {
  List<Resolution> options = _options,
  ValueChanged<Resolution>? onSelected,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: ResolutionDropdown(options: options, onSelected: onSelected),
    ),
  ),
);

void main() {
  group('R-15 — only generated options', () {
    testWidgets('lists exactly the options it was given', (tester) async {
      // Needs a handler: with none the dropdown is disabled by design, which
      // the D-09 test below relies on.
      await _pump(tester, onSelected: (_) {});
      await tester.tap(find.byType(DropdownButtonFormField<Resolution>));
      await tester.pumpAndSettle();

      for (final option in _options) {
        expect(
          find.textContaining('$option'),
          findsWidgets,
          reason: '$option is missing from the menu',
        );
      }
    });

    testWidgets('marks the device\'s own resolution', (tester) async {
      await _pump(tester);

      expect(find.textContaining('(native)'), findsWidgets);
    });

    testWidgets('offers nothing before a device is connected', (tester) async {
      await _pump(tester, options: const <Resolution>[]);

      expect(find.byType(DropdownButtonFormField<Resolution>), findsNothing);
      expect(find.textContaining('once a device is connected'), findsOneWidget);
    });

    testWidgets('reports the chosen option', (tester) async {
      Resolution? chosen;
      await _pump(tester, onSelected: (r) => chosen = r);

      await tester.tap(find.byType(DropdownButtonFormField<Resolution>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('864x1920').last);
      await tester.pumpAndSettle();

      expect(chosen, const Resolution(width: 864, height: 1920));
    });
  });

  group('R-15/R-16 — no free width and height anywhere', () {
    testWidgets('renders no text fields', (tester) async {
      // The failure this guards is someone adding a "custom size" box later.
      // A dropdown cannot express an off-ratio size; a text field can.
      await _pump(tester);

      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
    });

    test('the source file has no width or height input', () {
      // Structural, so the rule survives a redesign of this widget: the file
      // may not contain an editable field or a custom-size affordance.
      final source = File(
        [
          'lib',
          'features',
          'second_screen',
          'resolution_dropdown.dart',
        ].join(Platform.pathSeparator),
      ).readAsStringSync();

      for (final forbidden in <String>[
        'TextField',
        'TextFormField',
        'TextEditingController',
        'int.parse',
      ]) {
        expect(
          source,
          isNot(contains(forbidden)),
          reason:
              '$forbidden would open a path to an off-ratio resolution, '
              'which R-15 forbids',
        );
      }
    });

    testWidgets('says arrangement belongs to Windows', (tester) async {
      // R-16: TabBridge owns resolution only. Naming where the rest lives
      // stops the user hunting for controls that deliberately do not exist.
      await _pump(tester);

      expect(find.textContaining('Windows Display Settings'), findsOneWidget);
    });

    testWidgets('has no arrangement or orientation controls', (tester) async {
      await _pump(tester);

      for (final word in <String>[
        'Extend',
        'Duplicate',
        'Main display',
        'Orientation',
        'Portrait',
        'Landscape',
      ]) {
        expect(find.textContaining(word), findsNothing, reason: word);
      }
    });
  });

  group('D-09 — selecting does not apply', () {
    testWidgets('a selection with no handler changes nothing', (tester) async {
      // Applying a resolution goes through the display driver, which D-09 has
      // not decided. The widget must stay inert rather than pretend.
      await _pump(tester, onSelected: null);

      final field = tester.widget<DropdownButtonFormField<Resolution>>(
        find.byType(DropdownButtonFormField<Resolution>),
      );

      expect(
        field.onChanged,
        isNull,
        reason:
            'with no handler the dropdown should be disabled, not silently '
            'accept a choice it cannot act on',
      );
    });
  });
}
