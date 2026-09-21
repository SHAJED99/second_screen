// BE-12 done-when: every option preserves the native ratio within tolerance,
// and no free width/height path exists.
//
// Requires `fvm flutter build windows --debug`; fails rather than skips if the
// native library is absent.

@TestOn('windows')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/device/display_metrics.dart';
import 'package:tabbridge/domain/device/resolution.dart';
import 'package:tabbridge/platform/display_bridge.dart';

/// Real geometries, so the ratio check is not only exercised on round numbers.
const _devices = <String, DisplayMetrics>{
  'Redmi 10 2022 (20:9)': DisplayMetrics(
    width: 1080,
    height: 2400,
    density: 440,
  ),
  'tablet (16:10)': DisplayMetrics(width: 1200, height: 1920, density: 240),
  'old phone (16:9)': DisplayMetrics(width: 720, height: 1280, density: 320),
  'odd ratio': DisplayMetrics(width: 1179, height: 2556, density: 460),
};

void main() {
  group('resolutionOptions', () {
    test('offers the device its own resolution first', () {
      for (final entry in _devices.entries) {
        final options = resolutionOptions(entry.value);

        expect(options, isNotEmpty, reason: entry.key);
        expect(
          options.first,
          Resolution(width: entry.value.width, height: entry.value.height),
          reason: '${entry.key}: the native resolution must be offered',
        );
      }
    });

    test('every option preserves the native ratio within tolerance', () {
      for (final entry in _devices.entries) {
        final native = entry.value.width / entry.value.height;

        for (final option in resolutionOptions(entry.value)) {
          final drift = (option.aspectRatio - native).abs() / native;
          expect(
            drift,
            lessThan(0.01),
            reason:
                '${entry.key}: $option drifts ${(drift * 100).toStringAsFixed(3)}% '
                'from the native ratio',
          );
        }
      }
    });

    test('options descend, never repeat, and stay within the cap', () {
      for (final entry in _devices.entries) {
        final options = resolutionOptions(entry.value);

        expect(options.length, lessThanOrEqualTo(kResolutionMaxOptions));
        expect(options.toSet().length, options.length, reason: entry.key);

        for (var i = 1; i < options.length; i++) {
          expect(
            options[i].width,
            lessThan(options[i - 1].width),
            reason: '${entry.key}: options must descend',
          );
        }
      }
    });

    test('scaled options are even; the native one is passed through', () {
      // Odd dimensions break encoders, so scaled options are rounded to even.
      // The device's own resolution is exempt: a 1179-wide panel must be
      // offered 1179, not 1178, or its real geometry is unreachable.
      for (final entry in _devices.entries) {
        final options = resolutionOptions(entry.value);

        for (final option in options.skip(1)) {
          expect(option.width.isEven, isTrue, reason: '${entry.key} $option');
          expect(option.height.isEven, isTrue, reason: '${entry.key} $option');
        }
        for (final option in options) {
          expect(option.width, greaterThan(0));
          expect(option.height, greaterThan(0));
        }
      }
    });

    test('a tiny display still gets its own resolution', () {
      // The small-option floor must never remove the device's real geometry,
      // or the display could not be used at all.
      final options = resolutionOptions(
        const DisplayMetrics(width: 320, height: 480, density: 160),
      );

      expect(options, <Resolution>[const Resolution(width: 320, height: 480)]);
    });

    test('the same metrics always give the same options', () {
      const metrics = DisplayMetrics(width: 1080, height: 2400, density: 440);

      expect(resolutionOptions(metrics), resolutionOptions(metrics));
    });

    test('there is no way to ask for an arbitrary size', () {
      // R-15/R-16: options come from the device's geometry or not at all.
      // DisplayMetrics itself refuses a nonsensical geometry, so the only
      // input to the generator is already constrained.
      expect(
        () => DisplayMetrics(width: 0, height: 0, density: 160),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
