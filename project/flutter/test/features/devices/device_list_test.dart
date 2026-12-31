// FE-02 done-when: renders identity fields; empty state.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/device_identity.dart';
import 'package:tabbridge/features/devices/device_card.dart';
import 'package:tabbridge/features/devices/device_list.dart';

const _d3 = DeviceIdentity(
  serial: '0123456789ABCDEF',
  manufacturer: 'Xiaomi',
  model: 'Redmi 10 2022',
  release: '13',
  sdk: 33,
  buildId: 'TP1A.220624.014',
  abi: 'arm64-v8a',
);

const _tablet = DeviceIdentity(
  serial: 'TAB-0001',
  manufacturer: 'Samsung',
  model: 'Galaxy Tab A8',
  release: '11',
  sdk: 30,
  buildId: 'RP1A.200720.012',
  abi: 'arm64-v8a',
);

Future<void> _pump(WidgetTester tester, Widget child) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

void main() {
  group('DeviceList', () {
    testWidgets('shows an empty state that says what to do', (tester) async {
      await _pump(tester, const DeviceList(devices: <DeviceIdentity>[]));

      expect(find.text('No devices'), findsOneWidget);
      expect(find.byType(DeviceCard), findsNothing);
      expect(
        find.textContaining('USB'),
        findsOneWidget,
        reason: 'an empty list should tell the user how to fix it',
      );
    });

    testWidgets('the empty state does not blame adb', (tester) async {
      // ADB-BIN bundles adb, so a missing adb is never the user's problem and
      // must never appear as advice here.
      await _pump(tester, const DeviceList(devices: <DeviceIdentity>[]));

      expect(find.textContaining('adb'), findsNothing);
      expect(find.textContaining('platform-tools'), findsNothing);
    });

    testWidgets('renders one card per device', (tester) async {
      await _pump(
        tester,
        const DeviceList(devices: <DeviceIdentity>[_d3, _tablet]),
      );

      expect(find.byType(DeviceCard), findsNWidgets(2));
      expect(find.text('No devices'), findsNothing);
    });

    testWidgets('marks the selected device and reports taps', (tester) async {
      DeviceIdentity? tapped;

      await _pump(
        tester,
        DeviceList(
          devices: const <DeviceIdentity>[_d3, _tablet],
          selectedSerial: _d3.serial,
          onSelect: (device) => tapped = device,
        ),
      );

      final cards = tester.widgetList<DeviceCard>(find.byType(DeviceCard));
      expect(cards.first.selected, isTrue);
      expect(cards.last.selected, isFalse);

      await tester.tap(find.text('Samsung Galaxy Tab A8'));
      expect(tapped, _tablet);
    });
  });

  group('DeviceCard', () {
    testWidgets('renders every identity field', (tester) async {
      await _pump(tester, const DeviceCard(identity: _d3));

      expect(find.text('Xiaomi Redmi 10 2022'), findsOneWidget);
      expect(find.text('Android 13'), findsOneWidget);
      expect(find.text('API 33'), findsOneWidget);
      expect(find.text('arm64-v8a'), findsOneWidget);
      expect(find.text('TP1A.220624.014'), findsOneWidget);
      expect(find.text('0123456789ABCDEF'), findsOneWidget);
    });

    testWidgets('does not judge the device', (tester) async {
      // D-02/D-05: no OEM list, no version floor. A card that said
      // "unsupported" would be making a claim the ADR forbids; capability is
      // probed and reported by FE-04, not inferred from the identity here.
      await _pump(tester, const DeviceCard(identity: _tablet));

      for (final word in <String>[
        'Supported',
        'Unsupported',
        'Compatible',
        'Incompatible',
        'Too old',
      ]) {
        expect(find.textContaining(word), findsNothing, reason: word);
      }
    });

    testWidgets('shows device strings verbatim', (tester) async {
      // The identity is kept unnormalised on purpose (SH-03); the card must
      // not tidy it up either, or two devices could render identically.
      const odd = DeviceIdentity(
        serial: 'abc',
        manufacturer: 'XIAOMI',
        model: 'Redmi  10',
        release: '13',
        sdk: 33,
        buildId: 'X',
        abi: 'arm64-v8a',
      );

      await _pump(tester, const DeviceCard(identity: odd));

      expect(find.text('XIAOMI Redmi  10'), findsOneWidget);
    });
  });
}
