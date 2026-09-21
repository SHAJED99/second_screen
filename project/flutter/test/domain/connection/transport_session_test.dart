import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';

/// Exhaustive and without a `default`, so adding or renaming a value fails
/// `fvm flutter analyze`.
bool _carriesUsb(TransportSession t) => switch (t) {
  TransportSession.usb || TransportSession.both => true,
  TransportSession.none ||
  TransportSession.connecting ||
  TransportSession.wifi ||
  TransportSession.failed => false,
};

void main() {
  group('TransportSession', () {
    test('has exactly the six ADR §5 values', () {
      expect(TransportSession.values.map((v) => v.name), <String>[
        'none',
        'connecting',
        'usb',
        'wifi',
        'both',
        'failed',
      ]);
    });

    test('usb and both are the USB-carrying sessions', () {
      // The AOA branch of the D-05 rule is USB-only; BE-07 depends on this
      // distinction, so guard it here rather than leave it implicit.
      expect(TransportSession.values.where(_carriesUsb), <TransportSession>[
        TransportSession.usb,
        TransportSession.both,
      ]);
    });
  });
}
