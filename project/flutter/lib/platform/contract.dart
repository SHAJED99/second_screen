/// The native<->Dart channel schema (SH-04).
///
/// The other half is
/// `project/native/windows/include/tabbridge/tabbridge_contract.h`. Same
/// version, same names; `contract_test.dart` parses the header and fails if
/// the two drift apart.
///
/// **Names only.** Payloads are the accepted domain types — SH-01's five axes,
/// SH-02's reasons, SH-03's `DeviceIdentity` and `DisplayMetrics` — carried as
/// maps via their own `toMap`/`fromMap`, and enums via [enumToWire] /
/// [enumFromWire]. This file restates none of their fields, so each type has
/// exactly one definition.
///
/// Where a method's payload would need a type no accepted contract defines
/// yet, the name is declared here and the owning task supplies the shape. That
/// is a deliberate limit: inventing the type here would create a second,
/// unreviewed contract.
///
/// ADR D-08 / R-17: Flutter calls these and nothing else.
library;

/// Bumped whenever a method or event is added, removed or changes meaning.
/// Must equal `TABBRIDGE_CONTRACT_VERSION` in the header.
const int kContractVersion = 1;

/// Methods Dart may call on the native side.
///
/// SH-04 declares the name; the task named in each comment supplies the
/// behaviour. No method here exists for a task that does not.
enum ContractMethod {
  /// SH-04 — handshake. Returns the native side's [kContractVersion].
  version('contract.version'),

  /// BE-01 — `List<DeviceIdentity>`.
  devicesList('devices.list'),

  /// BE-02 — serial to `Authorisation`.
  devicesAuthorisation('devices.authorisation'),

  /// BE-03 — serial to `DisplayMetrics`.
  devicesDisplayMetrics('devices.displayMetrics'),

  /// BE-04 — serial to a `UhidCapability`.
  probeUhid('capabilities.probeUhid'),

  /// BE-05 — serial to an `AoaCapability`.
  probeAoa('capabilities.probeAoa'),

  /// BE-06 — the cached `DeviceCapabilities` for a serial, no re-probe.
  capabilitiesCached('capabilities.cached'),

  /// BE-07 — the D-05 path choice.
  mode2SelectPath('mode2.selectPath'),

  /// BE-08 — derived mode availability plus its `UnavailabilityReason`s.
  /// ADR N3: derived on demand, never stored.
  availabilityDerive('availability.derive'),

  /// BE-11 — install the renderer APK (D-06).
  apkInstall('apk.install'),

  /// BE-11 — whether it is installed.
  apkIsInstalled('apk.isInstalled'),

  /// BE-11 — remove it (R-09, the install stays revocable).
  apkRemove('apk.remove'),

  /// BE-12 — aspect-locked resolution options for a `DisplayMetrics` (R-15).
  resolutionOptions('display.resolutionOptions');

  const ContractMethod(this.wire);

  /// The string on the wire, identical to the header's `#define`.
  final String wire;
}

/// Events the native side pushes to Dart.
enum ContractEvent {
  /// BE-10 — a `Reachability` change.
  reachabilityChanged('reachability.changed'),

  /// BE-09 — a connection state transition. ADR N5 requires each to be marked
  /// auto-recoverable or needs-user; BE-09 owns that payload.
  connectionTransition('connection.transition');

  const ContractEvent(this.wire);

  /// The string on the wire, identical to the header's `#define`.
  final String wire;
}

/// Error code the native side returns for a method it does not know. The Dart
/// side raises [UnknownContractMethod] for the same condition.
const String kErrorUnknownMethod = 'contract.unknownMethod';

/// Base class for every contract violation, so a caller can catch the whole
/// boundary in one clause.
sealed class ContractError implements Exception {
  const ContractError(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// A method name that is not in [ContractMethod].
///
/// The done-when of SH-04: an unknown method is a typed error, never a silent
/// no-op and never a raw string passed through.
class UnknownContractMethod extends ContractError {
  UnknownContractMethod(this.wire)
    : super(
        'unknown method "$wire" — not in contract v$kContractVersion. '
        'A newer build may be talking to an older one.',
      );

  final String wire;
}

/// An event name that is not in [ContractEvent].
class UnknownContractEvent extends ContractError {
  UnknownContractEvent(this.wire)
    : super(
        'unknown event "$wire" — not in contract v$kContractVersion. '
        'A newer build may be talking to an older one.',
      );

  final String wire;
}

/// A value that is not one of an enum's cases.
class UnknownContractValue extends ContractError {
  UnknownContractValue(this.type, this.wire, Iterable<String> expected)
    : super(
        'unknown $type value "$wire" — expected one of ${expected.join(", ")}',
      );

  final String type;
  final String wire;
}

/// The two sides disagree on [kContractVersion].
class ContractVersionMismatch extends ContractError {
  ContractVersionMismatch(this.nativeVersion)
    : super(
        'native contract v$nativeVersion, Dart contract v$kContractVersion — '
        'the native library and the app are from different builds',
      );

  final int nativeVersion;
}

/// Resolves a wire name to a [ContractMethod], or throws
/// [UnknownContractMethod].
ContractMethod methodFromWire(String wire) {
  for (final m in ContractMethod.values) {
    if (m.wire == wire) return m;
  }
  throw UnknownContractMethod(wire);
}

/// Resolves a wire name to a [ContractEvent], or throws
/// [UnknownContractEvent].
ContractEvent eventFromWire(String wire) {
  for (final e in ContractEvent.values) {
    if (e.wire == wire) return e;
  }
  throw UnknownContractEvent(wire);
}

/// How every domain enum crosses the boundary: as its Dart name.
///
/// One rule for all of them rather than a codec per enum, so a new value is
/// carried automatically and cannot be forgotten in a hand-written table.
String enumToWire(Enum value) => value.name;

/// Reverses [enumToWire] over [values], or throws [UnknownContractValue].
T enumFromWire<T extends Enum>(List<T> values, String type, String wire) {
  for (final v in values) {
    if (v.name == wire) return v;
  }
  throw UnknownContractValue(type, wire, values.map((v) => v.name));
}

/// Checks the native side's reported version against [kContractVersion].
/// Throws [ContractVersionMismatch] if they differ.
void requireSupportedVersion(int nativeVersion) {
  if (nativeVersion != kContractVersion) {
    throw ContractVersionMismatch(nativeVersion);
  }
}
