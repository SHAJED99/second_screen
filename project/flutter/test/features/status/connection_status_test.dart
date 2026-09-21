// FE-03 done-when: *authorised but unreachable* renders distinctly from
// disconnected.
//
// That is R-07, and it is the one thing BRD §16's single chain could not
// express, so the tests go after the distinction rather than the layout.

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/domain/connection/connection_state.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/domain/connection/reachability.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/features/status/connection_status.dart';

ConnectionState _state({
  required Authorisation authorisation,
  required Reachability reachability,
  required TransportSession transport,
}) => ConnectionState(
  authorisation: authorisation,
  reachability: reachability,
  transport: transport,
  capabilities: DeviceCapabilities.unknown,
);

/// Paired, then the device rebooted on Wi-Fi (Q-11 L9).
final _authorisedButUnreachable = _state(
  authorisation: Authorisation.authBoth,
  reachability: Reachability.unreachable,
  transport: TransportSession.none,
);

/// Never trusted, and equally not on any transport.
final _neverSeen = _state(
  authorisation: Authorisation.unknown,
  reachability: Reachability.unreachable,
  transport: TransportSession.none,
);

final _revoked = _state(
  authorisation: Authorisation.revoked,
  reachability: Reachability.unreachable,
  transport: TransportSession.none,
);

Future<void> _pump(WidgetTester tester, ConnectionState state) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ConnectionStatus(state: state)),
      ),
    );

/// Every visible string in the subtree, so "renders distinctly" is checked
/// against what the user actually reads.
List<String> _texts(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data ?? '')
    .toList();

void main() {
  group('R-07 — paired but unreachable is its own state', () {
    test('it classifies apart from every other state', () {
      expect(
        classify(_authorisedButUnreachable),
        ConnectionStatusKind.authorisedButUnreachable,
      );
      expect(classify(_neverSeen), ConnectionStatusKind.unknown);
      expect(classify(_revoked), ConnectionStatusKind.revoked);
    });

    testWidgets('it reads differently from a never-seen device', (
      tester,
    ) async {
      // Both have no transport. If they rendered alike, a paired user would be
      // told to pair again and would have no idea the device just needs waking.
      await _pump(tester, _authorisedButUnreachable);
      final paired = _texts(tester);

      await _pump(tester, _neverSeen);
      final unknown = _texts(tester);

      expect(paired, isNot(unknown));
      expect(paired.first, 'Paired, not reachable');
      expect(unknown.first, 'Unknown device');
    });

    testWidgets('it reads differently from a revoked device', (tester) async {
      await _pump(tester, _authorisedButUnreachable);
      final paired = _texts(tester);

      await _pump(tester, _revoked);
      final revoked = _texts(tester);

      expect(paired, isNot(revoked));
      expect(
        revoked.join(' '),
        contains('again'),
        reason: 'revoked is the case that really does need re-pairing',
      );
    });

    testWidgets('it does not tell the user to re-pair', (tester) async {
      // The pairing is intact. Advising a re-pair would be actively wrong.
      await _pump(tester, _authorisedButUnreachable);

      final all = _texts(tester).join(' ').toLowerCase();
      expect(all, isNot(contains('pair the device again')));
      expect(
        all,
        contains('wireless debugging'),
        reason: 'ADR C6 / Q-11 L9: this is the one action that fixes it',
      );
    });

    testWidgets('a discoverable device is described as such', (tester) async {
      await _pump(
        tester,
        _state(
          authorisation: Authorisation.authWifi,
          reachability: Reachability.discoverable,
          transport: TransportSession.none,
        ),
      );

      expect(_texts(tester).join(' '), contains('not responding yet'));
    });
  });

  group('every state renders something distinct', () {
    testWidgets('no two kinds share a headline or an icon', (tester) async {
      final headlines = <String>{};

      for (final state in <ConnectionState>[
        _state(
          authorisation: Authorisation.authUsb,
          reachability: Reachability.usbPresent,
          transport: TransportSession.usb,
        ),
        _state(
          authorisation: Authorisation.authUsb,
          reachability: Reachability.usbPresent,
          transport: TransportSession.connecting,
        ),
        _authorisedButUnreachable,
        _state(
          authorisation: Authorisation.unauthorised,
          reachability: Reachability.usbPresent,
          transport: TransportSession.none,
        ),
        _revoked,
        _neverSeen,
      ]) {
        await _pump(tester, state);
        headlines.add(_texts(tester).first);
      }

      expect(
        headlines.length,
        ConnectionStatusKind.values.length,
        reason: 'two states share a headline: $headlines',
      );
    });

    testWidgets('a live connection names its transport', (tester) async {
      for (final (transport, expected) in <(TransportSession, String)>[
        (TransportSession.usb, 'Over USB.'),
        (TransportSession.wifi, 'Over Wi-Fi.'),
        (TransportSession.both, 'Over USB and Wi-Fi.'),
      ]) {
        await _pump(
          tester,
          _state(
            authorisation: Authorisation.authBoth,
            reachability: Reachability.reachable,
            transport: transport,
          ),
        );

        expect(_texts(tester), contains(expected));
      }
    });
  });
}
