/// Authorisation — axis A of the connection contract (ADR.md §5).
///
/// Durable: survives reboots of either machine. ADR N1 forbids collapsing this
/// axis with Reachability; a device can be authorised and unreachable at the
/// same time, which is the normal state after an Android reboot on Wi-Fi
/// (R-07).
enum Authorisation {
  /// `UNKNOWN` — never seen.
  unknown,

  /// `UNAUTHORISED` — seen, but the RSA host key was not accepted.
  unauthorised,

  /// `AUTH_USB` — RSA host key accepted over USB.
  authUsb,

  /// `AUTH_WIFI` — a wireless-debugging pairing record exists.
  authWifi,

  /// `AUTH_BOTH` — authorised on both transports.
  authBoth,

  /// `REVOKED` — the user revoked authorisations; a full re-pair is required.
  revoked,
}
