import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/map_field.dart';
import 'package:tabbridge/domain/device/resolution.dart';

void main() {
  group('Resolution', () {
    const r = Resolution(width: 1080, height: 2400);

    test('round-trips through a map', () {
      expect(Resolution.fromMap(r.toMap()), r);
    });

    test('reports its aspect ratio', () {
      expect(r.aspectRatio, closeTo(1080 / 2400, 1e-12));
    });

    test('compares by value', () {
      expect(r.hashCode, const Resolution(width: 1080, height: 2400).hashCode);
      expect(r == const Resolution(width: 1080, height: 1920), isFalse);
    });

    test('a missing field fails at the boundary', () {
      expect(
        () => Resolution.fromMap(const {'width': 1080}),
        throwsA(isA<MapFieldError>()),
      );
    });

    test('rejects a non-positive dimension', () {
      expect(
        () => Resolution(width: 0, height: 100),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
