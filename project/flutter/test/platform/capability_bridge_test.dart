// BE-07 done-when: UHID available -> UHID; UHID unavailable + AOA + USB ->
// AOA; neither -> none with a reason.
//
// The rule is normative in ADR.md "D-05 - the probe rule", so this walks every
// combination rather than a few examples.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/domain/connection/mode2_path.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/domain/connection/unavailability_reason.dart';
import 'package:tabbridge/platform/capability_bridge.dart';

const _liveTransports = <TransportSession>{
  TransportSession.usb,
  TransportSession.wifi,
  TransportSession.both,
};

const _usbTransports = <TransportSession>{
  TransportSession.usb,
  TransportSession.both,
};

DeviceCapabilities _caps(UhidCapability uhid, AoaCapability aoa) =>
    DeviceCapabilities(uhid: uhid, aoa: aoa, renderer: RendererCapability.none);

void main() {
  group('selectMode2Path - the D-05 rule', () {
    test('UHID available on a live transport always wins', () {
      for (final aoa in AoaCapability.values) {
        for (final transport in _liveTransports) {
          final selection = selectMode2Path(
            _caps(UhidCapability.available, aoa),
            transport,
          );

          expect(
            selection.path,
            Mode2Path.uhid,
            reason: 'uhid available, aoa ${aoa.name}, ${transport.name}',
          );
          expect(selection.reason, isNull);
          expect(selection.isAvailable, isTrue);
        }
      }
    });

    test('AOA is taken only when UHID is unavailable and USB is up', () {
      for (final uhid in UhidCapability.values) {
        for (final transport in TransportSession.values) {
          final selection = selectMode2Path(
            _caps(uhid, AoaCapability.available),
            transport,
          );

          final expectAoa =
              uhid != UhidCapability.available &&
              _usbTransports.contains(transport);

          expect(
            selection.path == Mode2Path.aoa,
            expectAoa,
            reason: 'uhid ${uhid.name}, aoa available, ${transport.name}',
          );
        }
      }
    });

    test('AOA is never chosen on Wi-Fi alone - it is USB-only', () {
      final selection = selectMode2Path(
        _caps(UhidCapability.deniedPolicy, AoaCapability.available),
        TransportSession.wifi,
      );

      expect(selection.path, Mode2Path.none);
      expect(selection.reason, UnavailabilityReason.usbRequired);
    });

    test('no path always carries a reason, and a path never does', () {
      for (final uhid in UhidCapability.values) {
        for (final aoa in AoaCapability.values) {
          for (final transport in TransportSession.values) {
            final selection = selectMode2Path(_caps(uhid, aoa), transport);

            if (selection.path == Mode2Path.none) {
              expect(
                selection.reason,
                isNotNull,
                reason:
                    'D-05 binds every refusal to a stated reason: '
                    '${uhid.name}/${aoa.name}/${transport.name}',
              );
            } else {
              expect(selection.reason, isNull);
            }
          }
        }
      }
    });
  });

  group('the stated reason (R-06)', () {
    test('not connected outranks everything else', () {
      for (final transport in <TransportSession>[
        TransportSession.none,
        TransportSession.connecting,
        TransportSession.failed,
      ]) {
        for (final uhid in UhidCapability.values) {
          for (final aoa in AoaCapability.values) {
            expect(
              selectMode2Path(_caps(uhid, aoa), transport).reason,
              UnavailabilityReason.notConnected,
              reason: '${transport.name} with ${uhid.name}/${aoa.name}',
            );
          }
        }
      }
    });

    test('an unfinished probe says so instead of claiming unavailable', () {
      // ADR N3: "not yet known" is not the same answer as "unavailable".
      expect(
        selectMode2Path(
          _caps(UhidCapability.unknown, AoaCapability.unknown),
          TransportSession.usb,
        ).reason,
        UnavailabilityReason.capabilitiesUnknown,
      );
      expect(
        selectMode2Path(
          _caps(UhidCapability.deniedPolicy, AoaCapability.unknown),
          TransportSession.usb,
        ).reason,
        UnavailabilityReason.capabilitiesUnknown,
      );
    });

    test('the three D-05 cases stay distinguishable', () {
      // OEM-denied UHID, no host driver and not connected must not collapse
      // into one message.
      final noDriver = selectMode2Path(
        _caps(UhidCapability.deniedPolicy, AoaCapability.noHostDriver),
        TransportSession.usb,
      ).reason;
      final unsupported = selectMode2Path(
        _caps(UhidCapability.deniedPolicy, AoaCapability.unsupported),
        TransportSession.usb,
      ).reason;
      final offline = selectMode2Path(
        _caps(UhidCapability.deniedPolicy, AoaCapability.noHostDriver),
        TransportSession.none,
      ).reason;

      expect(noDriver, UnavailabilityReason.noHostUsbDriver);
      expect(unsupported, UnavailabilityReason.aoaUnsupported);
      expect(offline, UnavailabilityReason.notConnected);
      expect(<Object?>{noDriver, unsupported, offline}.length, 3);
    });
  });

  group('the enum indices the boundary relies on', () {
    test('the header mirrors the Dart declaration order', () {
      // Values cross as their index, so a reordered Dart enum would silently
      // change meaning on the native side. Parse the header and pin them.
      final header = File(
        [
          '..',
          'native',
          'windows',
          'include',
          'tabbridge',
          'tabbridge_capability.h',
        ].join(Platform.pathSeparator),
      );
      expect(header.existsSync(), isTrue, reason: header.path);
      final source = header.readAsStringSync();

      int defined(String name) {
        final match = RegExp('#define\\s+$name\\s+(\\d+)').firstMatch(source);
        expect(match, isNotNull, reason: '$name is not defined in the header');
        return int.parse(match!.group(1)!);
      }

      expect(
        defined('TABBRIDGE_UHID_DENIED_POLICY'),
        UhidCapability.deniedPolicy.index,
      );
      expect(
        defined('TABBRIDGE_AOA_UNSUPPORTED'),
        AoaCapability.unsupported.index,
      );
      expect(defined('TABBRIDGE_TRANSPORT_BOTH'), TransportSession.both.index);
      expect(
        defined('TABBRIDGE_TRANSPORT_FAILED'),
        TransportSession.failed.index,
      );
      expect(
        defined('TABBRIDGE_REASON_CAPABILITIES_UNKNOWN'),
        UnavailabilityReason.capabilitiesUnknown.index,
      );
      expect(
        defined('TABBRIDGE_REASON_USB_REQUIRED'),
        UnavailabilityReason.usbRequired.index,
      );
      expect(defined('TABBRIDGE_MODE2_PATH_AOA'), Mode2Path.aoa.index);
    });
  });
}
