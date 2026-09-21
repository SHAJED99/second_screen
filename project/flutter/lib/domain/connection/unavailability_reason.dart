/// Why a mode is unavailable (R-06, F-33).
///
/// ADR N3 makes availability derived and never stored, which only pays off if
/// the derivation can say *why*. D-05 is explicit that the UI must tell three
/// cases apart — OEM policy denied UHID, no host USB driver, not connected —
/// so they are three distinct values here rather than one "unavailable".
///
/// Extended 2026-09-22 (REASONS) by three more, after BE-07 and BE-08 showed
/// the original five could not state a reason for every reachable state.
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

  /// Mode 2: UHID is denied and the device does not speak AOA either, so no
  /// input path exists.
  ///
  /// Distinct from [noHostUsbDriver]: nothing on the host can fix this.
  aoaUnsupported,

  /// Mode 2: the only usable path is AOA, which is USB-only, and the device
  /// is connected over Wi-Fi.
  ///
  /// ADR D-04 accepts a device being wireless-incapable for Mode 2; this is
  /// how the user is told that plugging in would work.
  usbRequired,

  /// Either mode: the capability probe has not run yet, so availability is
  /// unknown rather than false.
  ///
  /// ADR N3 derives availability on demand, and "not yet known" is not the
  /// same answer as "unavailable" — saying the latter would be a lie the UI
  /// would have to retract a moment later.
  capabilitiesUnknown,
}
