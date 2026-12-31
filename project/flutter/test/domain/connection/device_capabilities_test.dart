import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';

/// Exhaustive and without a `default`, so adding or renaming a value fails
/// `fvm flutter analyze`.
bool _uhidUsable(UhidCapability c) => switch (c) {
  UhidCapability.available => true,
  UhidCapability.unknown || UhidCapability.deniedPolicy => false,
};

bool _aoaUsable(AoaCapability c) => switch (c) {
  AoaCapability.available => true,
  AoaCapability.unknown ||
  AoaCapability.noHostDriver ||
  AoaCapability.unsupported => false,
};

bool _rendererPresent(RendererCapability c) => switch (c) {
  RendererCapability.apk => true,
  RendererCapability.none => false,
};

void main() {
  group('device capability enums', () {
    test('uhid has the three ADR §5 values, including DENIED_POLICY', () {
      expect(UhidCapability.values.map((v) => v.name), <String>[
        'unknown',
        'available',
        'deniedPolicy',
      ]);
    });

    test('aoa has the four ADR §5 values, including NO_HOST_DRIVER', () {
      expect(AoaCapability.values.map((v) => v.name), <String>[
        'unknown',
        'available',
        'noHostDriver',
        'unsupported',
      ]);
    });

    test('aoa does not carry OWNED_BY_OTHER', () {
      // P-CAP-1 in project/docs/validation/README.md proposes this fourth
      // value after the spacedesk contention in VR-002, but it is PROPOSED and
      // the accepted ADR is not amended. Adding it here without that amendment
      // is the mistake this test guards against.
      expect(
        AoaCapability.values.map((v) => v.name),
        isNot(contains('ownedByOther')),
      );
    });

    test('renderer has the two ADR §5 values', () {
      // research/q14 lists a third, PUSHED_PROCESS; D-06 struck it.
      expect(RendererCapability.values.map((v) => v.name), <String>[
        'none',
        'apk',
      ]);
      expect(
        RendererCapability.values.map((v) => v.name),
        isNot(contains('pushedProcess')),
      );
    });

    test('exactly one value of each enum counts as usable', () {
      expect(UhidCapability.values.where(_uhidUsable).length, 1);
      expect(AoaCapability.values.where(_aoaUsable).length, 1);
      expect(RendererCapability.values.where(_rendererPresent).length, 1);
    });
  });

  group('DeviceCapabilities', () {
    const probed = DeviceCapabilities(
      uhid: UhidCapability.deniedPolicy,
      aoa: AoaCapability.available,
      renderer: RendererCapability.apk,
    );

    test('holds the three axis values', () {
      expect(probed.uhid, UhidCapability.deniedPolicy);
      expect(probed.aoa, AoaCapability.available);
      expect(probed.renderer, RendererCapability.apk);
    });

    test('compares by value, so BE-06 can cache and BE-09 can diff', () {
      expect(
        probed,
        const DeviceCapabilities(
          uhid: UhidCapability.deniedPolicy,
          aoa: AoaCapability.available,
          renderer: RendererCapability.apk,
        ),
      );
      expect(
        probed.hashCode,
        const DeviceCapabilities(
          uhid: UhidCapability.deniedPolicy,
          aoa: AoaCapability.available,
          renderer: RendererCapability.apk,
        ).hashCode,
      );
      expect(probed == DeviceCapabilities.unknown, isFalse);
    });

    test('unknown probes nothing', () {
      expect(DeviceCapabilities.unknown.uhid, UhidCapability.unknown);
      expect(DeviceCapabilities.unknown.aoa, AoaCapability.unknown);
      expect(DeviceCapabilities.unknown.renderer, RendererCapability.none);
    });
  });
}
