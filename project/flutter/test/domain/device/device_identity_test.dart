import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/device_identity.dart';
import 'package:tabbridge/domain/device/map_field.dart';

const _d3 = DeviceIdentity(
  serial: '0123456789ABCDEF',
  manufacturer: 'Xiaomi',
  model: 'Redmi 10 2022',
  release: '13',
  sdk: 33,
  buildId: 'TP1A.220624.014',
  abi: 'arm64-v8a',
);

void main() {
  group('DeviceIdentity', () {
    test('round-trips through a map', () {
      expect(DeviceIdentity.fromMap(_d3.toMap()), _d3);
    });

    test('carries all seven contracted fields through the map', () {
      expect(_d3.toMap().keys, <String>[
        'serial',
        'manufacturer',
        'model',
        'release',
        'sdk',
        'buildId',
        'abi',
      ]);
    });

    test('compares by value, so a device list can be diffed', () {
      expect(DeviceIdentity.fromMap(_d3.toMap()).hashCode, _d3.hashCode);
      expect(
        _d3 == DeviceIdentity.fromMap({..._d3.toMap(), 'sdk': 34}),
        isFalse,
      );
    });

    test('a missing field fails at the boundary, naming the field', () {
      final incomplete = Map<String, Object?>.from(_d3.toMap())
        ..remove('buildId');

      expect(
        () => DeviceIdentity.fromMap(incomplete),
        throwsA(
          isA<MapFieldError>().having(
            (e) => e.message,
            'message',
            contains('DeviceIdentity.buildId'),
          ),
        ),
      );
    });

    test('a wrongly typed field fails rather than coercing', () {
      // sdk arriving as the string "33" is the realistic native-side slip:
      // adb returns text, and a forgotten parse must not reach the UI.
      expect(
        () => DeviceIdentity.fromMap({..._d3.toMap(), 'sdk': '33'}),
        throwsA(isA<MapFieldError>()),
      );
    });

    test('keeps device strings verbatim', () {
      // D-02/D-05: these are never matched against an OEM support list, so
      // no normalising, trimming or case-folding may creep in.
      const odd = DeviceIdentity(
        serial: '  spaced  ',
        manufacturer: 'XIAOMI',
        model: 'Redmi  10',
        release: '13',
        sdk: 33,
        buildId: 'TP1A.220624.014',
        abi: 'arm64-v8a',
      );

      expect(DeviceIdentity.fromMap(odd.toMap()).serial, '  spaced  ');
      expect(DeviceIdentity.fromMap(odd.toMap()).manufacturer, 'XIAOMI');
    });
  });
}
