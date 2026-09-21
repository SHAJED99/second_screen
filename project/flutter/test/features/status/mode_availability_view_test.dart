// FE-04 done-when: each UnavailabilityReason renders a distinct message.
//
// That is the binding half of D-05 and R-06 — the UI must tell OEM-denied
// UHID from a missing host driver from not being connected — so the tests go
// after distinctness and wording, not layout.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/mode_availability.dart';
import 'package:tabbridge/domain/connection/unavailability_reason.dart';
import 'package:tabbridge/features/status/mode_availability_view.dart';

Future<void> _pump(WidgetTester tester, ModeAvailability availability) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ModeAvailabilityView(availability: availability)),
      ),
    );

List<String> _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data ?? '')
    .toList();

void main() {
  group('R-06 — every reason says something different', () {
    test('no two reasons share a message', () {
      final messages = UnavailabilityReason.values.map(messageFor).toSet();

      expect(
        messages.length,
        UnavailabilityReason.values.length,
        reason:
            'two reasons render identically, so the user cannot tell '
            'them apart — which is exactly what D-05 forbids',
      );
    });

    test('every message is non-empty and a real sentence', () {
      for (final reason in UnavailabilityReason.values) {
        final message = messageFor(reason);

        expect(message.trim(), isNotEmpty, reason: reason.name);
        expect(
          message.length,
          greaterThan(15),
          reason: '${reason.name} is too terse to be an explanation',
        );
      }
    });

    test('the three D-05 cases read differently', () {
      expect(
        <String>{
          messageFor(UnavailabilityReason.uhidDeniedByPolicy),
          messageFor(UnavailabilityReason.noHostUsbDriver),
          messageFor(UnavailabilityReason.notConnected),
        }.length,
        3,
      );
    });

    test('no message blames the user for the OEM policy', () {
      // Q-08: UHID availability is the manufacturer's SELinux policy. Telling
      // the user to enable something would send them looking for a setting
      // that does not exist.
      final message = messageFor(
        UnavailabilityReason.uhidDeniedByPolicy,
      ).toLowerCase();

      expect(message, contains('manufacturer'));
      expect(message, isNot(contains('enable')));
      expect(message, isNot(contains('permission')));
    });

    test('an unfinished probe reads as pending, not as a refusal', () {
      // ADR N3: "not yet known" is not "unavailable".
      final message = messageFor(
        UnavailabilityReason.capabilitiesUnknown,
      ).toLowerCase();

      expect(message, contains('checking'));
      expect(message, isNot(contains('cannot')));
      expect(message, isNot(contains('not supported')));
    });
  });

  group('the view', () {
    testWidgets('shows both modes as available when they are', (tester) async {
      await _pump(
        tester,
        const ModeAvailability(
          mode1: true,
          mode2: true,
          reasons: <UnavailabilityReason>{},
        ),
      );

      expect(find.text('Available'), findsNWidgets(2));
      expect(find.text('Second screen'), findsOneWidget);
      expect(find.text('Mouse and keyboard'), findsOneWidget);
    });

    testWidgets('shows every reason that applies, not just one', (
      tester,
    ) async {
      // A device can be missing the renderer and have UHID denied at once.
      await _pump(
        tester,
        const ModeAvailability(
          mode1: false,
          mode2: false,
          reasons: <UnavailabilityReason>{
            UnavailabilityReason.noRenderer,
            UnavailabilityReason.uhidDeniedByPolicy,
            UnavailabilityReason.noHostUsbDriver,
          },
        ),
      );

      final texts = _texts(tester);
      expect(texts, contains(messageFor(UnavailabilityReason.noRenderer)));
      expect(
        texts,
        contains(messageFor(UnavailabilityReason.uhidDeniedByPolicy)),
      );
      expect(texts, contains(messageFor(UnavailabilityReason.noHostUsbDriver)));
      expect(find.text('Available'), findsNothing);
    });

    testWidgets('routes each reason to the mode it explains', (tester) async {
      // noDisplayDriver is a Mode 1 problem; it must not appear under mouse
      // and keyboard, which would be a nonsense explanation.
      await _pump(
        tester,
        const ModeAvailability(
          mode1: false,
          mode2: true,
          reasons: <UnavailabilityReason>{UnavailabilityReason.noDisplayDriver},
        ),
      );

      expect(
        _texts(tester),
        contains(messageFor(UnavailabilityReason.noDisplayDriver)),
      );
      expect(
        find.text('Available'),
        findsOneWidget,
        reason: 'mode 2 is still available and should say so',
      );
    });

    testWidgets('a USB-only device is told so, not told it failed', (
      tester,
    ) async {
      // D-04 accepts a wireless-incapable Mode 2 as legitimate.
      await _pump(
        tester,
        const ModeAvailability(
          mode1: true,
          mode2: false,
          reasons: <UnavailabilityReason>{UnavailabilityReason.usbRequired},
        ),
      );

      final joined = _texts(tester).join(' ').toLowerCase();
      expect(joined, contains('usb cable'));
      expect(joined, isNot(contains('error')));
      expect(joined, isNot(contains('failed')));
    });
  });
}
