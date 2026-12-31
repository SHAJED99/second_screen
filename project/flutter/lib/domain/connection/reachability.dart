/// Reachability — axis B of the connection contract (ADR.md §5).
///
/// Volatile: changes with cable and network events. Kept separate from
/// Authorisation by ADR N1, so that *authorised but unreachable* stays
/// expressible (R-07).
enum Reachability {
  /// `UNREACHABLE` — not present on any transport.
  unreachable,

  /// `USB_PRESENT` — enumerated on USB.
  usbPresent,

  /// `DISCOVERABLE` — answering mDNS, not yet connected.
  discoverable,

  /// `REACHABLE` — address known and responding.
  reachable,
}
