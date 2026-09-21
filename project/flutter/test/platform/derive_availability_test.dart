// BE-08 done-when: matches the ADR §5 formulas exactly, and no persisted
// availability field exists.
//
// "Exactly" is checked by reimplementing the two formulas from the ADR text
// here, independently of the native code, and comparing across all 288 input
// combinations. A shared helper would let one bug satisfy both sides.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/domain/connection/host_capabilities.dart';
import 'package:tabbridge/domain/connection/mode_availability.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/domain/connection/unavailability_reason.dart';
import 'package:tabbridge/platform/capability_bridge.dart';

/// ADR §5: `transport in {USB, WIFI, BOTH}`.
const _live = <TransportSession>{
  TransportSession.usb,
  TransportSession.wifi,
  TransportSession.both,
};

/// ADR §5: `transport == USB`. BOTH carries USB, so AOA works there too.
const _usb = <TransportSession>{TransportSession.usb, TransportSession.both};

/// mode2_available = (uhid == AVAILABLE and transport in {USB, WIFI, BOTH})
///                or (aoa  == AVAILABLE and transport == USB)
bool _adrMode2(DeviceCapabilities c, TransportSession t) =>
    (c.uhid == UhidCapability.available && _live.contains(t)) ||
    (c.aoa == AoaCapability.available && _usb.contains(t));

/// mode1_available = display_driver == INSTALLED
///                and renderer == APK
///                and transport in {USB, WIFI, BOTH}
bool _adrMode1(DeviceCapabilities c, HostCapabilities h, TransportSession t) =>
    h.displayDriver == DisplayDriverCapability.installed &&
    c.renderer == RendererCapability.apk &&
    _live.contains(t);

/// Every combination of the axes the formulas consult.
Iterable<(DeviceCapabilities, HostCapabilities, TransportSession)>
_allCombinations() sync* {
  for (final uhid in UhidCapability.values) {
    for (final aoa in AoaCapability.values) {
      for (final renderer in RendererCapability.values) {
        for (final driver in DisplayDriverCapability.values) {
          for (final transport in TransportSession.values) {
            yield (
              DeviceCapabilities(uhid: uhid, aoa: aoa, renderer: renderer),
              HostCapabilities(
                displayDriver: driver,
                inputCapture: InputCaptureMode.user,
              ),
              transport,
            );
          }
        }
      }
    }
  }
}

ModeAvailability _derive(
  (DeviceCapabilities, HostCapabilities, TransportSession) input,
) => deriveModeAvailability(
  capabilities: input.$1,
  host: input.$2,
  transport: input.$3,
);

String _label((DeviceCapabilities, HostCapabilities, TransportSession) input) =>
    'uhid=${input.$1.uhid.name} aoa=${input.$1.aoa.name} '
    'renderer=${input.$1.renderer.name} '
    'driver=${input.$2.displayDriver.name} transport=${input.$3.name}';

void main() {
  group('deriveModeAvailability matches ADR §5', () {
    test('covers every combination of the axes the formulas read', () {
      // 3 uhid x 4 aoa x 2 renderer x 2 driver x 6 transport.
      expect(_allCombinations().length, 288);
    });

    test('mode 1 matches the ADR formula on every combination', () {
      for (final input in _allCombinations()) {
        expect(
          _derive(input).mode1,
          _adrMode1(input.$1, input.$2, input.$3),
          reason: _label(input),
        );
      }
    });

    test('mode 2 matches the ADR formula on every combination', () {
      for (final input in _allCombinations()) {
        expect(
          _derive(input).mode2,
          _adrMode2(input.$1, input.$3),
          reason: _label(input),
        );
      }
    });

    test('AOA alone never enables mode 2 over Wi-Fi', () {
      // The formula says transport == USB for the AOA branch; BOTH counts,
      // WIFI does not. This is the clause easiest to get subtly wrong.
      for (final uhid in <UhidCapability>[
        UhidCapability.unknown,
        UhidCapability.deniedPolicy,
      ]) {
        final availability = deriveModeAvailability(
          capabilities: DeviceCapabilities(
            uhid: uhid,
            aoa: AoaCapability.available,
            renderer: RendererCapability.apk,
          ),
          host: const HostCapabilities(
            displayDriver: DisplayDriverCapability.installed,
            inputCapture: InputCaptureMode.user,
          ),
          transport: TransportSession.wifi,
        );

        expect(availability.mode2, isFalse, reason: uhid.name);
        expect(availability.mode1, isTrue, reason: 'mode 1 is unaffected');
      }
    });
  });

  group('every refusal is explained (R-06)', () {
    test('an unavailable mode always has at least one reason', () {
      for (final input in _allCombinations()) {
        final availability = _derive(input);

        if (!availability.mode1) {
          expect(
            availability.mode1Reasons,
            isNotEmpty,
            reason: 'mode 1 unavailable with no reason: ${_label(input)}',
          );
        }
        if (!availability.mode2) {
          expect(
            availability.mode2Reasons,
            isNotEmpty,
            reason: 'mode 2 unavailable with no reason: ${_label(input)}',
          );
        }
      }
    });

    test('reasons are empty exactly when both modes are available', () {
      for (final input in _allCombinations()) {
        final availability = _derive(input);

        expect(
          availability.reasons.isEmpty,
          availability.mode1 && availability.mode2,
          reason: _label(input),
        );
      }
    });

    test('OEM-denied UHID is stated even when AOA also fails', () {
      // R-06 names this case specifically: the user must be able to tell it
      // from a missing host driver.
      final availability = deriveModeAvailability(
        capabilities: const DeviceCapabilities(
          uhid: UhidCapability.deniedPolicy,
          aoa: AoaCapability.noHostDriver,
          renderer: RendererCapability.apk,
        ),
        host: const HostCapabilities(
          displayDriver: DisplayDriverCapability.installed,
          inputCapture: InputCaptureMode.user,
        ),
        transport: TransportSession.usb,
      );

      expect(
        availability.reasons,
        containsAll(<UnavailabilityReason>[
          UnavailabilityReason.uhidDeniedByPolicy,
          UnavailabilityReason.noHostUsbDriver,
        ]),
      );
    });

    test('an unprobed device is unknown, not unavailable-for-good', () {
      final availability = deriveModeAvailability(
        capabilities: const DeviceCapabilities(
          uhid: UhidCapability.unknown,
          aoa: AoaCapability.unknown,
          renderer: RendererCapability.apk,
        ),
        host: const HostCapabilities(
          displayDriver: DisplayDriverCapability.installed,
          inputCapture: InputCaptureMode.user,
        ),
        transport: TransportSession.usb,
      );

      expect(availability.mode2, isFalse);
      expect(
        availability.reasons,
        contains(UnavailabilityReason.capabilitiesUnknown),
      );
    });

    test('a disconnected device reports notConnected for both modes', () {
      for (final transport in <TransportSession>[
        TransportSession.none,
        TransportSession.connecting,
        TransportSession.failed,
      ]) {
        final availability = deriveModeAvailability(
          capabilities: const DeviceCapabilities(
            uhid: UhidCapability.available,
            aoa: AoaCapability.available,
            renderer: RendererCapability.apk,
          ),
          host: const HostCapabilities(
            displayDriver: DisplayDriverCapability.installed,
            inputCapture: InputCaptureMode.user,
          ),
          transport: transport,
        );

        expect(availability.mode1, isFalse, reason: transport.name);
        expect(availability.mode2, isFalse, reason: transport.name);
        expect(
          availability.mode1Reasons,
          contains(UnavailabilityReason.notConnected),
        );
        expect(
          availability.mode2Reasons,
          contains(UnavailabilityReason.notConnected),
        );
      }
    });
  });

  group('R-05 — derived, never stored', () {
    test('ModeAvailability has no persistence of any kind', () {
      // "no persisted mode_available field exists". Every other value type in
      // this project round-trips through a map; this one deliberately must
      // not, or it could be written somewhere and read back stale.
      final source = File(
        [
          'lib',
          'domain',
          'connection',
          'mode_availability.dart',
        ].join(Platform.pathSeparator),
      ).readAsStringSync();

      expect(source, isNot(contains('toMap')));
      expect(source, isNot(contains('fromMap')));
      expect(source, isNot(contains('toJson')));
    });

    test('the same axes always derive the same answer', () {
      // Recomputed, not remembered: two calls with the same inputs agree, and
      // changing an input changes the answer immediately.
      const caps = DeviceCapabilities(
        uhid: UhidCapability.available,
        aoa: AoaCapability.available,
        renderer: RendererCapability.apk,
      );
      const host = HostCapabilities(
        displayDriver: DisplayDriverCapability.installed,
        inputCapture: InputCaptureMode.user,
      );

      final connected = deriveModeAvailability(
        capabilities: caps,
        host: host,
        transport: TransportSession.usb,
      );

      expect(
        connected,
        deriveModeAvailability(
          capabilities: caps,
          host: host,
          transport: TransportSession.usb,
        ),
      );
      expect(
        deriveModeAvailability(
          capabilities: caps,
          host: host,
          transport: TransportSession.none,
        ),
        isNot(connected),
      );
    });
  });
}
