/// Which input path Mode 2 uses on a given device (R-03, ADR D-05).
///
/// Chosen by BE-07 from the probed capabilities and the live transport; both
/// paths are first-class under D-07, and neither is a fallback in the sense of
/// being second-rate — AOA is simply USB-only.
enum Mode2Path {
  /// No path is usable; the accompanying reason says why.
  none,

  /// `/dev/uhid`, over any live transport.
  uhid,

  /// Android Open Accessory, USB only.
  aoa,
}
