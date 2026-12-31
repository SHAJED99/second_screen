import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/host_capabilities.dart';

/// Exhaustive and without a `default`, so adding or renaming a value fails
/// `fvm flutter analyze`.
bool _driverReady(DisplayDriverCapability c) => switch (c) {
  DisplayDriverCapability.installed => true,
  DisplayDriverCapability.absent => false,
};

bool _coversElevatedWindows(InputCaptureMode m) => switch (m) {
  InputCaptureMode.service => true,
  InputCaptureMode.user => false,
};

void main() {
  group('host capability enums', () {
    test('displayDriver has the two ADR §5 values', () {
      expect(DisplayDriverCapability.values.map((v) => v.name), <String>[
        'absent',
        'installed',
      ]);
    });

    test('inputCapture has the two ADR §5 values', () {
      expect(InputCaptureMode.values.map((v) => v.name), <String>[
        'user',
        'service',
      ]);
    });

    test('only service covers elevated windows', () {
      // D-10 is still open; this records the distinction the decision turns
      // on without choosing a side.
      expect(
        InputCaptureMode.values.where(_coversElevatedWindows),
        <InputCaptureMode>[InputCaptureMode.service],
      );
      expect(
        DisplayDriverCapability.values.where(_driverReady),
        <DisplayDriverCapability>[DisplayDriverCapability.installed],
      );
    });
  });

  group('HostCapabilities', () {
    const host = HostCapabilities(
      displayDriver: DisplayDriverCapability.installed,
      inputCapture: InputCaptureMode.user,
    );

    test('holds both fields', () {
      expect(host.displayDriver, DisplayDriverCapability.installed);
      expect(host.inputCapture, InputCaptureMode.user);
    });

    test('compares by value', () {
      expect(
        host,
        const HostCapabilities(
          displayDriver: DisplayDriverCapability.installed,
          inputCapture: InputCaptureMode.user,
        ),
      );
      expect(
        host ==
            const HostCapabilities(
              displayDriver: DisplayDriverCapability.absent,
              inputCapture: InputCaptureMode.user,
            ),
        isFalse,
      );
    });
  });
}
