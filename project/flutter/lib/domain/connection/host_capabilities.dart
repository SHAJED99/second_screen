/// Host capabilities — axis E of the connection contract (ADR.md §5).
///
/// Per Windows install, not per device.
library;

/// Whether the virtual display driver is installed on this host.
enum DisplayDriverCapability {
  /// `ABSENT` — not installed; Mode 1 cannot be offered.
  absent,

  /// `INSTALLED` — present, so Mode 1 clears its host-side precondition.
  installed,
}

/// How Mode 2 captures Windows input.
///
/// Which of these a build uses is **D-10**, still open: a normal-integrity
/// process cannot swallow input bound for elevated windows, and the SYSTEM
/// service that can carries a documented security cost. Both values are
/// defined here because ADR §5 names both; nothing in this file picks one.
enum InputCaptureMode {
  /// `USER` — hooks in a normal user process.
  user,

  /// `SERVICE` — a SYSTEM service, covering elevated windows.
  service,
}

/// The two host-side capabilities.
///
/// As with DeviceCapabilities, no availability member: R-05 and ADR N3 make
/// mode availability derived, never stored.
class HostCapabilities {
  const HostCapabilities({
    required this.displayDriver,
    required this.inputCapture,
  });

  final DisplayDriverCapability displayDriver;
  final InputCaptureMode inputCapture;

  @override
  bool operator ==(Object other) =>
      other is HostCapabilities &&
      other.displayDriver == displayDriver &&
      other.inputCapture == inputCapture;

  @override
  int get hashCode => Object.hash(displayDriver, inputCapture);

  @override
  String toString() =>
      'HostCapabilities(displayDriver: ${displayDriver.name}, '
      'inputCapture: ${inputCapture.name})';
}
