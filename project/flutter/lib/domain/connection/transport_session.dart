/// Transport session — axis C of the connection contract (ADR.md §5).
///
/// The live channel(s). ADR N4: USB and Wi-Fi are distinct transports with
/// distinct lifecycles, so [both] is a value rather than two flags.
enum TransportSession {
  /// `NONE` — no channel.
  none,

  /// `CONNECTING` — a channel is being established.
  connecting,

  /// `USB` — connected over USB only.
  usb,

  /// `WIFI` — connected over Wi-Fi only.
  wifi,

  /// `BOTH` — connected over USB and Wi-Fi at once.
  both,

  /// `FAILED` — the attempt failed.
  failed,
}
