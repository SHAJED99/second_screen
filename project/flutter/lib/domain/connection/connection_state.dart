import 'authorisation.dart';
import 'device_capabilities.dart';
import 'reachability.dart';
import 'transport_session.dart';

/// The connection as the five ADR §5 axes, together (R-07).
///
/// ADR N1 forbids collapsing authorisation into reachability, and this type is
/// where that matters: [isAuthorisedButUnreachable] is a state BRD §16's single
/// chain could not express, and it is the normal one after an Android reboot on
/// Wi-Fi.
class ConnectionState {
  const ConnectionState({
    required this.authorisation,
    required this.reachability,
    required this.transport,
    required this.capabilities,
  });

  /// A device that has never been seen.
  static const ConnectionState initial = ConnectionState(
    authorisation: Authorisation.unknown,
    reachability: Reachability.unreachable,
    transport: TransportSession.none,
    capabilities: DeviceCapabilities.unknown,
  );

  final Authorisation authorisation;
  final Reachability reachability;
  final TransportSession transport;
  final DeviceCapabilities capabilities;

  /// Trust is intact; the device simply is not listening.
  ///
  /// The one state that needs the user, and the reason the axes stay separate.
  bool get isAuthorisedButUnreachable =>
      const <Authorisation>{
        Authorisation.authUsb,
        Authorisation.authWifi,
        Authorisation.authBoth,
      }.contains(authorisation) &&
      reachability == Reachability.unreachable;

  /// Never authorised, or authorisation was revoked — a different problem, and
  /// a different remedy, from being unreachable.
  bool get isUntrusted =>
      authorisation == Authorisation.unknown ||
      authorisation == Authorisation.unauthorised ||
      authorisation == Authorisation.revoked;

  ConnectionState copyWith({
    Authorisation? authorisation,
    Reachability? reachability,
    TransportSession? transport,
    DeviceCapabilities? capabilities,
  }) => ConnectionState(
    authorisation: authorisation ?? this.authorisation,
    reachability: reachability ?? this.reachability,
    transport: transport ?? this.transport,
    capabilities: capabilities ?? this.capabilities,
  );

  @override
  bool operator ==(Object other) =>
      other is ConnectionState &&
      other.authorisation == authorisation &&
      other.reachability == reachability &&
      other.transport == transport &&
      other.capabilities == capabilities;

  @override
  int get hashCode =>
      Object.hash(authorisation, reachability, transport, capabilities);

  @override
  String toString() =>
      'ConnectionState(${authorisation.name}, ${reachability.name}, '
      '${transport.name}, $capabilities)';
}

/// The events that move the connection, from the table in
/// `project/docs/research/q14-connection-state-model.md`, plus the two ADR
/// D-12 added for the transport attempt q14's diagram draws but its table
/// omits. New values go at the end: an event crosses the boundary as its index.
enum ConnectionEvent {
  usbAttached,
  usbDetached,
  wifiConnected,
  wifiLost,
  ipChanged,
  mdnsSeen,
  androidRebootedUsb,
  androidRebootedWifi,
  wirelessDebuggingDisabled,
  windowsRebooted,
  authRevoked,
  probeUhidFailed,
  probeAoaNoDriver,
  modeStart,
  modeStop,

  /// D-12 — the USB channel came up: `CONNECTING` becomes `USB`. Provisionally
  /// an authorised, live adb link over USB; Q-03 may replace what counts.
  usbConnected,

  /// D-12 — the transport attempt failed: `CONNECTING` becomes `FAILED`.
  transportFailed,
}

/// ADR N5: every transition is marked one of these.
enum Recovery {
  /// TabBridge will get back on its own; the UI should not nag.
  auto,

  /// The user has to do something — re-enable wireless debugging, plug in,
  /// re-authorise, install a driver.
  needsUser,
}

/// The result of applying one event: where the connection landed, and whether
/// anyone needs to be told.
class ConnectionTransition {
  const ConnectionTransition({required this.state, required this.recovery});

  final ConnectionState state;
  final Recovery recovery;

  @override
  bool operator ==(Object other) =>
      other is ConnectionTransition &&
      other.state == state &&
      other.recovery == recovery;

  @override
  int get hashCode => Object.hash(state, recovery);

  @override
  String toString() => 'ConnectionTransition($state, ${recovery.name})';
}
