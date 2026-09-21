/// Why a mode is unavailable (R-06, F-33).
///
/// ADR N3 makes availability derived and never stored, which only pays off if
/// the derivation can say *why*. D-05 is explicit that the UI must tell three
/// cases apart — OEM policy denied UHID, no host USB driver, not connected —
/// so they are three distinct values here rather than one "unavailable".
///
/// Produced by the native derivation (BE-08), consumed by the UI (FE-04).
/// BE-08 returns a set: more than one reason can hold at once, and a single
/// value would force an arbitrary choice between them.
enum UnavailabilityReason {
  /// Mode 2, UHID path: the OEM's SELinux policy refuses `/dev/uhid`.
  ///
  /// Q-08 established this is policy, not an Android version, so it is a
  /// permanent property of that build — not a retryable failure. ADR N2 keeps
  /// it cached until the OS build string changes.
  uhidDeniedByPolicy,

  /// Mode 2, AOA path: the device speaks AOA but Windows has no WinUSB
  /// binding for it.
  ///
  /// Q-13: the remedy is host-side, which is why this is distinct from a
  /// device-side denial.
  noHostUsbDriver,

  /// Either mode: no transport session is up, so nothing can be offered yet.
  notConnected,

  /// Mode 1: the renderer APK is not installed on the device (D-06).
  noRenderer,

  /// Mode 1: the virtual display driver is not installed on this host.
  noDisplayDriver,
}
