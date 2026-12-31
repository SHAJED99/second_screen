// BE-09 done-when: AUTH_* with UNREACHABLE is representable and distinct from
// disconnected, and every transition is tagged auto-recoverable or needs-user.
//
// The transitions come from the event table in
// project/docs/research/q14-connection-state-model.md, plus ADR D-12's two.

@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tabbridge/domain/connection/authorisation.dart';
import 'package:tabbridge/domain/connection/connection_state.dart';
import 'package:tabbridge/domain/connection/device_capabilities.dart';
import 'package:tabbridge/domain/connection/host_capabilities.dart';
import 'package:tabbridge/domain/connection/reachability.dart';
import 'package:tabbridge/domain/connection/transport_session.dart';
import 'package:tabbridge/domain/connection/unavailability_reason.dart';
import 'package:tabbridge/platform/capability_bridge.dart';

/// A device paired both ways, live on Wi-Fi, fully probed — the state an
/// Android reboot then disturbs.
const _pairedOnWifi = ConnectionState(
  authorisation: Authorisation.authBoth,
  reachability: Reachability.reachable,
  transport: TransportSession.wifi,
  capabilities: DeviceCapabilities(
    uhid: UhidCapability.available,
    aoa: AoaCapability.available,
    renderer: RendererCapability.apk,
  ),
);

const _pairedOnUsb = ConnectionState(
  authorisation: Authorisation.authUsb,
  reachability: Reachability.usbPresent,
  transport: TransportSession.usb,
  capabilities: DeviceCapabilities(
    uhid: UhidCapability.available,
    aoa: AoaCapability.available,
    renderer: RendererCapability.apk,
  ),
);

void main() {
  group('the state BRD §16 could not express (R-07)', () {
    test('an Android reboot on Wi-Fi keeps trust and loses reach', () {
      final after = applyConnectionEvent(
        _pairedOnWifi,
        ConnectionEvent.androidRebootedWifi,
      );

      expect(
        after.state.authorisation,
        Authorisation.authBoth,
        reason: 'ADR N1: a reboot does not revoke an RSA key',
      );
      expect(after.state.reachability, Reachability.unreachable);
      expect(after.state.isAuthorisedButUnreachable, isTrue);
      expect(after.recovery, Recovery.needsUser);
    });

    test('authorised-but-unreachable is distinct from never-trusted', () {
      // Both have no transport. Conflating them would tell a paired user to
      // re-pair, and an unpaired user to just plug in.
      final unreachable = applyConnectionEvent(
        _pairedOnWifi,
        ConnectionEvent.androidRebootedWifi,
      ).state;
      final revoked = applyConnectionEvent(
        _pairedOnWifi,
        ConnectionEvent.authRevoked,
      ).state;

      expect(unreachable.reachability, revoked.reachability);
      expect(unreachable.isAuthorisedButUnreachable, isTrue);
      expect(revoked.isAuthorisedButUnreachable, isFalse);
      expect(revoked.isUntrusted, isTrue);
      expect(unreachable, isNot(revoked));
    });

    test('disabling wireless debugging lands in the same place', () {
      // Q-11: indistinguishable from the device's side, so it must be
      // indistinguishable here too.
      expect(
        applyConnectionEvent(
          _pairedOnWifi,
          ConnectionEvent.wirelessDebuggingDisabled,
        ),
        applyConnectionEvent(
          _pairedOnWifi,
          ConnectionEvent.androidRebootedWifi,
        ),
      );
    });

    test('an Android reboot on USB recovers by itself', () {
      // ADR C6: USB is the reboot-immune path. The renderer is gone, but
      // nothing needs the user.
      final after = applyConnectionEvent(
        _pairedOnUsb,
        ConnectionEvent.androidRebootedUsb,
      );

      expect(after.state.capabilities.renderer, RendererCapability.none);
      expect(after.state.authorisation, Authorisation.authUsb);
      expect(after.recovery, Recovery.auto);
    });
  });

  group('ADR N5 — every transition is tagged', () {
    test('every event from every state yields a recovery tag', () {
      for (final event in ConnectionEvent.values) {
        for (final state in <ConnectionState>[
          ConnectionState.initial,
          _pairedOnUsb,
          _pairedOnWifi,
        ]) {
          final transition = applyConnectionEvent(state, event);

          expect(
            Recovery.values,
            contains(transition.recovery),
            reason: '${event.name} from $state',
          );
        }
      }
    });

    test('only the events the user can act on are needs-user', () {
      const needsUser = <ConnectionEvent>{
        ConnectionEvent.androidRebootedWifi,
        ConnectionEvent.wirelessDebuggingDisabled,
        ConnectionEvent.authRevoked,
        ConnectionEvent.probeAoaNoDriver,
        ConnectionEvent.transportFailed,
      };

      for (final event in ConnectionEvent.values) {
        expect(
          applyConnectionEvent(_pairedOnWifi, event).recovery,
          needsUser.contains(event) ? Recovery.needsUser : Recovery.auto,
          reason: event.name,
        );
      }
    });
  });

  group('ADR N4 — USB and Wi-Fi have separate lifecycles', () {
    test('losing the cable on BOTH leaves Wi-Fi up', () {
      const both = ConnectionState(
        authorisation: Authorisation.authBoth,
        reachability: Reachability.usbPresent,
        transport: TransportSession.both,
        capabilities: DeviceCapabilities(
          uhid: UhidCapability.available,
          aoa: AoaCapability.available,
          renderer: RendererCapability.apk,
        ),
      );

      final after = applyConnectionEvent(both, ConnectionEvent.usbDetached);

      expect(after.state.transport, TransportSession.wifi);
      expect(after.state.reachability, isNot(Reachability.unreachable));
      expect(after.recovery, Recovery.auto);
    });

    test('unplugging the only transport loses the AOA session', () {
      final after = applyConnectionEvent(
        _pairedOnUsb,
        ConnectionEvent.usbDetached,
      );

      expect(after.state.transport, TransportSession.none);
      expect(after.state.reachability, Reachability.unreachable);
      expect(
        after.state.capabilities.aoa,
        AoaCapability.unknown,
        reason:
            'the accessory session dies with the cable, so a cached '
            'AVAILABLE would be a lie',
      );
      expect(
        after.state.isAuthorisedButUnreachable,
        isTrue,
        reason: 'still trusted, just unplugged',
      );
    });

    test('losing Wi-Fi on BOTH leaves USB up', () {
      const both = ConnectionState(
        authorisation: Authorisation.authBoth,
        reachability: Reachability.usbPresent,
        transport: TransportSession.both,
        capabilities: DeviceCapabilities.unknown,
      );

      expect(
        applyConnectionEvent(both, ConnectionEvent.wifiLost).state.transport,
        TransportSession.usb,
      );
    });
  });

  group('probe results (ADR N2)', () {
    test('a denied UHID probe sticks and does not need the user', () {
      final after = applyConnectionEvent(
        _pairedOnUsb,
        ConnectionEvent.probeUhidFailed,
      );

      expect(after.state.capabilities.uhid, UhidCapability.deniedPolicy);
      expect(
        after.recovery,
        Recovery.auto,
        reason: 'the AOA path is tried next; there is nothing to ask for',
      );
    });

    test('a missing host driver does need the user', () {
      final after = applyConnectionEvent(
        _pairedOnUsb,
        ConnectionEvent.probeAoaNoDriver,
      );

      expect(after.state.capabilities.aoa, AoaCapability.noHostDriver);
      expect(after.recovery, Recovery.needsUser);
    });
  });

  group('sessions do not move the axes', () {
    test('starting and stopping a mode changes nothing', () {
      for (final event in <ConnectionEvent>[
        ConnectionEvent.modeStart,
        ConnectionEvent.modeStop,
      ]) {
        expect(
          applyConnectionEvent(_pairedOnUsb, event).state,
          _pairedOnUsb,
          reason: event.name,
        );
      }
    });

    test('a Windows reboot drops the session but keeps the pairing', () {
      final after = applyConnectionEvent(
        _pairedOnWifi,
        ConnectionEvent.windowsRebooted,
      );

      expect(after.state.transport, TransportSession.none);
      expect(after.state.capabilities.renderer, RendererCapability.none);
      expect(after.state.authorisation, Authorisation.authBoth);
      expect(after.recovery, Recovery.auto);
    });
  });

  group('ADR D-12 — the transport attempt ends', () {
    final attached = applyConnectionEvent(
      ConnectionState.initial.copyWith(
        authorisation: Authorisation.authUsb,
        capabilities: const DeviceCapabilities(
          uhid: UhidCapability.available,
          aoa: AoaCapability.noHostDriver,
          renderer: RendererCapability.none,
        ),
      ),
      ConnectionEvent.usbAttached,
    ).state;

    test('usb_attached still only starts the attempt', () {
      expect(attached.transport, TransportSession.connecting);
      expect(attached.reachability, Reachability.usbPresent);
    });

    test('usb_connected takes CONNECTING to USB, by itself', () {
      final after = applyConnectionEvent(
        attached,
        ConnectionEvent.usbConnected,
      );

      expect(after.state.transport, TransportSession.usb);
      expect(after.state.reachability, Reachability.usbPresent);
      expect(after.state.authorisation, Authorisation.authUsb);
      expect(after.recovery, Recovery.auto);
    });

    test('a live USB device is no longer "not connected"', () {
      final live = applyConnectionEvent(
        attached,
        ConnectionEvent.usbConnected,
      ).state;
      final availability = deriveModeAvailability(
        capabilities: live.capabilities,
        host: const HostCapabilities(
          displayDriver: DisplayDriverCapability.absent,
          inputCapture: InputCaptureMode.user,
        ),
        transport: live.transport,
      );

      expect(availability.mode2, isTrue, reason: 'UHID over the USB link');
      expect(
        availability.reasons,
        isNot(contains(UnavailabilityReason.notConnected)),
      );
    });

    test('usb_connected alongside Wi-Fi makes BOTH', () {
      expect(
        applyConnectionEvent(
          _pairedOnWifi,
          ConnectionEvent.usbConnected,
        ).state.transport,
        TransportSession.both,
      );
    });

    test('transport_failed takes CONNECTING to FAILED and needs the user', () {
      final after = applyConnectionEvent(
        attached,
        ConnectionEvent.transportFailed,
      );

      expect(after.state.transport, TransportSession.failed);
      expect(after.state.reachability, Reachability.usbPresent);
      expect(after.state.authorisation, Authorisation.authUsb);
      expect(after.recovery, Recovery.needsUser);
    });

    test('a channel already up is not failed by it', () {
      expect(
        applyConnectionEvent(
          _pairedOnUsb,
          ConnectionEvent.transportFailed,
        ).state.transport,
        TransportSession.usb,
      );
    });

    test('the q14 events keep their indices; the header agrees', () {
      final header = File(
        [
          '..',
          'native',
          'windows',
          'include',
          'tabbridge',
          'tabbridge_capability.h',
        ].join(Platform.pathSeparator),
      ).readAsStringSync();
      int defined(String name) => int.parse(
        RegExp(
          r'#define\s+TABBRIDGE_EVENT_' + name + r'\s+(\d+)',
        ).firstMatch(header)!.group(1)!,
      );

      expect(ConnectionEvent.modeStop.index, 14);
      expect(defined('USB_CONNECTED'), ConnectionEvent.usbConnected.index);
      expect(
        defined('TRANSPORT_FAILED'),
        ConnectionEvent.transportFailed.index,
      );
      expect(defined('MAX'), ConnectionEvent.values.length - 1);
    });
  });
}
