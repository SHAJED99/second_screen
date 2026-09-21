import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/display_metrics.dart';
import 'package:tabbridge/domain/device/map_field.dart';

const _metrics = DisplayMetrics(width: 1080, height: 2400, density: 440);

void main() {
  group('DisplayMetrics', () {
    test('round-trips through a map', () {
      expect(DisplayMetrics.fromMap(_metrics.toMap()), _metrics);
    });

    test('carries all three contracted fields through the map', () {
      expect(_metrics.toMap().keys, <String>['width', 'height', 'density']);
    });

    test('compares by value', () {
      expect(
        DisplayMetrics.fromMap(_metrics.toMap()).hashCode,
        _metrics.hashCode,
      );
      expect(
        _metrics ==
            const DisplayMetrics(width: 1080, height: 1920, density: 440),
        isFalse,
      );
    });

    test('a missing field fails at the boundary, naming the field', () {
      final incomplete = Map<String, Object?>.from(_metrics.toMap())
        ..remove('density');

      expect(
        () => DisplayMetrics.fromMap(incomplete),
        throwsA(
          isA<MapFieldError>().having(
            (e) => e.message,
            'message',
            contains('DisplayMetrics.density'),
          ),
        ),
      );
    });

    test('rejects a non-positive dimension', () {
      // A zero width would make BE-12's aspect-ratio maths divide by zero and
      // silently emit nonsense options, which R-15 forbids.
      expect(
        () => DisplayMetrics(width: 0, height: 2400, density: 440),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => DisplayMetrics(width: 1080, height: -1, density: 440),
        throwsA(isA<AssertionError>()),
      );
    });

    test('exposes no resolution options of its own', () {
      // BE-12 owns resolution generation and it is native. If this type ever
      // grows an options list, R-17/D-08 has been crossed.
      expect(_metrics.toMap().keys.length, 3);
    });
  });
}
