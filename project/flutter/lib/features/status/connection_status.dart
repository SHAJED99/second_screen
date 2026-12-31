// Flutter's StreamBuilder exports a ConnectionState of its own. Ours is the
// ADR §5 one, so material's is hidden rather than prefixing the domain type
// everywhere it is used.
import 'package:flutter/material.dart' hide ConnectionState;

import '../../domain/connection/authorisation.dart';
import '../../domain/connection/connection_state.dart';
import '../../domain/connection/reachability.dart';
import '../../domain/connection/transport_session.dart';

/// How one connection state reads to a user (R-07).
///
/// The whole point of the five-axis model is that *authorised but unreachable*
/// is not "disconnected": trust is intact and the remedy is different. Those
/// two must never share a line of text, an icon or a colour.
enum ConnectionStatusKind {
  /// Live on at least one transport.
  connected,

  /// Mid-handshake.
  connecting,

  /// `AUTH_* ∧ UNREACHABLE` — the state BRD §16's single chain could not hold.
  authorisedButUnreachable,

  /// Seen, but the RSA key was never accepted.
  unauthorised,

  /// The user revoked authorisation; a full re-pair is required.
  revoked,

  /// Never seen.
  unknown,
}

/// Classifies a state for display. Pure, so FE tests need no native build.
///
/// Order matters: authorisation is checked before reachability for the
/// untrusted cases and after it for the trusted ones, which is exactly the
/// distinction ADR N1 keeps the axes separate to preserve.
ConnectionStatusKind classify(ConnectionState state) {
  if (state.authorisation == Authorisation.revoked) {
    return ConnectionStatusKind.revoked;
  }
  if (state.authorisation == Authorisation.unauthorised) {
    return ConnectionStatusKind.unauthorised;
  }
  if (state.authorisation == Authorisation.unknown) {
    return ConnectionStatusKind.unknown;
  }
  // Connectivity is a property of the transport, not of the authorisation.
  // Keying it off trust would call a paired-but-idle device "connected".
  return switch (state.transport) {
    TransportSession.usb ||
    TransportSession.wifi ||
    TransportSession.both => ConnectionStatusKind.connected,
    TransportSession.connecting => ConnectionStatusKind.connecting,
    TransportSession.none ||
    TransportSession.failed => ConnectionStatusKind.authorisedButUnreachable,
  };
}

/// A one-line connection status with the action it implies.
class ConnectionStatus extends StatelessWidget {
  const ConnectionStatus({required this.state, super.key});

  final ConnectionState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final kind = classify(state);
    final detail = _detail(kind, state);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(_icon(kind), size: 20, color: _colour(kind, theme.colorScheme)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(_headline(kind), style: theme.textTheme.titleSmall),
              const SizedBox(height: 2),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _headline(ConnectionStatusKind kind) => switch (kind) {
    ConnectionStatusKind.connected => 'Connected',
    ConnectionStatusKind.connecting => 'Connecting',
    ConnectionStatusKind.authorisedButUnreachable => 'Paired, not reachable',
    ConnectionStatusKind.unauthorised => 'Not authorised',
    ConnectionStatusKind.revoked => 'Authorisation revoked',
    ConnectionStatusKind.unknown => 'Unknown device',
  };

  /// What the user should do, which is where the R-07 distinction pays off:
  /// a paired-but-unreachable device needs waking, not re-pairing.
  static String _detail(ConnectionStatusKind kind, ConnectionState state) =>
      switch (kind) {
        ConnectionStatusKind.connected => switch (state.transport) {
          TransportSession.usb => 'Over USB.',
          TransportSession.wifi => 'Over Wi-Fi.',
          TransportSession.both => 'Over USB and Wi-Fi.',
          TransportSession.none ||
          TransportSession.connecting ||
          TransportSession.failed => 'Reachable.',
        },
        ConnectionStatusKind.connecting => 'Establishing a channel.',
        // Trust is intact in all three; only the next step differs.
        ConnectionStatusKind.authorisedButUnreachable =>
          switch (state.reachability) {
            Reachability.discoverable =>
              'Seen on the network but not responding yet.',
            Reachability.usbPresent => 'Plugged in, but no session yet.',
            Reachability.reachable => 'Reachable, but no session yet.',
            Reachability.unreachable =>
              'Still paired. Plug it in, or re-enable wireless debugging '
                  'on the device — it turns itself off after a reboot.',
          },
        ConnectionStatusKind.unauthorised =>
          'Accept the debugging prompt on the device.',
        ConnectionStatusKind.revoked =>
          'Authorisation was revoked. Pair the device again.',
        ConnectionStatusKind.unknown => 'Connect the device to pair it.',
      };

  static IconData _icon(ConnectionStatusKind kind) => switch (kind) {
    ConnectionStatusKind.connected => Icons.link,
    ConnectionStatusKind.connecting => Icons.sync,
    // Deliberately not link_off: the link is down but the pairing is not.
    ConnectionStatusKind.authorisedButUnreachable => Icons.cloud_off_outlined,
    ConnectionStatusKind.unauthorised => Icons.lock_outline,
    ConnectionStatusKind.revoked => Icons.gpp_bad_outlined,
    ConnectionStatusKind.unknown => Icons.help_outline,
  };

  static Color _colour(ConnectionStatusKind kind, ColorScheme scheme) =>
      switch (kind) {
        ConnectionStatusKind.connected => scheme.primary,
        ConnectionStatusKind.connecting => scheme.onSurfaceVariant,
        ConnectionStatusKind.authorisedButUnreachable => scheme.tertiary,
        ConnectionStatusKind.unauthorised ||
        ConnectionStatusKind.revoked => scheme.error,
        ConnectionStatusKind.unknown => scheme.outline,
      };
}
