import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/reachability.dart';

/// Exhaustive and without a `default`, so adding or renaming a value fails
/// `fvm flutter analyze`.
bool _isOnSomeTransport(Reachability r) => switch (r) {
  Reachability.usbPresent ||
  Reachability.discoverable ||
  Reachability.reachable => true,
  Reachability.unreachable => false,
};

void main() {
  group('Reachability', () {
    test('has exactly the four ADR §5 values', () {
      expect(Reachability.values.map((v) => v.name), <String>[
        'unreachable',
        'usbPresent',
        'discoverable',
        'reachable',
      ]);
    });

    test('unreachable is the only value that is on no transport', () {
      expect(
        Reachability.values.where((r) => !_isOnSomeTransport(r)),
        <Reachability>[Reachability.unreachable],
      );
    });
  });
}
