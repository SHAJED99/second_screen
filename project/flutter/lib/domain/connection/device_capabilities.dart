/// Device capabilities — axis D of the connection contract (ADR.md §5).
///
/// Probed on the device and cached per device (ADR N2, R-04). No OEM list
/// exists: D-05 replaced it with runtime probing, so every value here is a
/// measured fact about one device, never a lookup.
library;

/// `/dev/uhid` availability. Q-08 found this is OEM SELinux policy rather than
/// an Android version floor, which is why [deniedPolicy] is a first-class,
/// sticky value and not an error.
enum UhidCapability {
  /// `UNKNOWN` — not probed yet.
  unknown,

  /// `AVAILABLE` — the device grants `/dev/uhid` to the shell UID.
  available,

  /// `DENIED_POLICY` — the OEM's SELinux policy refuses it. ADR N2: sticky
  /// until the OS build string changes; do not re-probe every connect.
  deniedPolicy,
}

/// Android Open Accessory support, as seen from this host.
enum AoaCapability {
  /// `UNKNOWN` — not probed yet.
  unknown,

  /// `AVAILABLE` — the device speaks AOA and the host can reach it.
  available,

  /// `NO_HOST_DRIVER` — the device is capable; the Windows side has no WinUSB
  /// binding. Q-13: the remedy is host-side, so this is distinct from
  /// [unsupported].
  noHostDriver,

  /// `UNSUPPORTED` — the device does not speak AOA.
  unsupported,
}

/// Whether the Mode 1 renderer is present on the device.
///
/// Two values, per ADR §5. D-06 struck the pushed-process renderer, so the
/// third value in `research/q14-connection-state-model.md` is not carried over.
enum RendererCapability {
  /// `NONE` — no renderer installed.
  none,

  /// `APK` — the TabBridge APK is installed (D-06, auto-installed over ADB).
  apk,
}

/// The three device-side capabilities, as one cached value (R-04).
///
/// Deliberately has no `mode1Available` or `mode2Available` member: R-05 and
/// ADR N3 require availability to be derived and never stored, and the
/// derivation itself is native (BE-08), not Dart (D-08).
class DeviceCapabilities {
  const DeviceCapabilities({
    required this.uhid,
    required this.aoa,
    required this.renderer,
  });

  /// Nothing probed yet. Not a default — a caller must say so explicitly.
  static const DeviceCapabilities unknown = DeviceCapabilities(
    uhid: UhidCapability.unknown,
    aoa: AoaCapability.unknown,
    renderer: RendererCapability.none,
  );

  final UhidCapability uhid;
  final AoaCapability aoa;
  final RendererCapability renderer;

  @override
  bool operator ==(Object other) =>
      other is DeviceCapabilities &&
      other.uhid == uhid &&
      other.aoa == aoa &&
      other.renderer == renderer;

  @override
  int get hashCode => Object.hash(uhid, aoa, renderer);

  @override
  String toString() =>
      'DeviceCapabilities(uhid: ${uhid.name}, aoa: ${aoa.name}, '
      'renderer: ${renderer.name})';
}
