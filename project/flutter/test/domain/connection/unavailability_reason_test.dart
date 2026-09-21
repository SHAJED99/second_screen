import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/unavailability_reason.dart';

/// Which mode a reason can block. A record, not a Set, because Dart sets
/// compare by identity and these are compared by value below.
///
/// Exhaustive and without a `default`, so adding or renaming a value fails
/// `fvm flutter analyze`.
({bool mode1, bool mode2}) _blocks(UnavailabilityReason r) => switch (r) {
  UnavailabilityReason.uhidDeniedByPolicy ||
  UnavailabilityReason.noHostUsbDriver => (mode1: false, mode2: true),
  UnavailabilityReason.noRenderer ||
  UnavailabilityReason.noDisplayDriver => (mode1: true, mode2: false),
  UnavailabilityReason.notConnected => (mode1: true, mode2: true),
};

void main() {
  group('UnavailabilityReason', () {
    test('has exactly the five contracted values', () {
      expect(UnavailabilityReason.values.map((v) => v.name), <String>[
        'uhidDeniedByPolicy',
        'noHostUsbDriver',
        'notConnected',
        'noRenderer',
        'noDisplayDriver',
      ]);
    });

    test('the three D-05 cases are distinct values', () {
      // The binding half of D-05: "the UI must distinguish OEM policy denied
      // UHID from no USB driver from not connected". Collapsing any two of
      // these would satisfy a naive "is it unavailable" check and still break
      // the requirement, so assert distinctness directly.
      const d05 = <UnavailabilityReason>{
        UnavailabilityReason.uhidDeniedByPolicy,
        UnavailabilityReason.noHostUsbDriver,
        UnavailabilityReason.notConnected,
      };
      expect(d05.length, 3);
    });

    test('every value is distinct and self-describing', () {
      // FE-04 renders one message per value, so duplicates there would be
      // indistinguishable to the user.
      expect(
        UnavailabilityReason.values.map((v) => v.name).toSet().length,
        UnavailabilityReason.values.length,
      );
    });

    test('each mode has at least one reason that blocks only it', () {
      expect(
        UnavailabilityReason.values.where(
          (r) => _blocks(r) == (mode1: true, mode2: false),
        ),
        isNotEmpty,
      );
      expect(
        UnavailabilityReason.values.where(
          (r) => _blocks(r) == (mode1: false, mode2: true),
        ),
        isNotEmpty,
      );
    });

    test('notConnected is the only reason common to both modes', () {
      expect(
        UnavailabilityReason.values.where(
          (r) => _blocks(r) == (mode1: true, mode2: true),
        ),
        <UnavailabilityReason>[UnavailabilityReason.notConnected],
      );
    });
  });
}
