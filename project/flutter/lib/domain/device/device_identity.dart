import 'map_field.dart';

/// What the device reports about itself (R-01).
///
/// Read over ADB by BE-01. Every field is a raw device string, kept verbatim:
/// D-02 and D-05 rule out matching these against an OEM support list, so
/// nothing here is normalised, parsed for meaning, or used to gate a feature.
/// It is display and cache-key material only.
///
/// [buildId] carries the caching contract: ADR N2 keeps a `DENIED_POLICY`
/// capability result until the OS build string changes, and this is that
/// string (R-04, BE-06).
class DeviceIdentity {
  const DeviceIdentity({
    required this.serial,
    required this.manufacturer,
    required this.model,
    required this.release,
    required this.sdk,
    required this.buildId,
    required this.abi,
  });

  /// Rebuilds an identity from a native-side map. Throws [MapFieldError] if a
  /// field is missing or the wrong type.
  factory DeviceIdentity.fromMap(Map<String, Object?> map) => DeviceIdentity(
    serial: readField<String>(map, 'DeviceIdentity', 'serial'),
    manufacturer: readField<String>(map, 'DeviceIdentity', 'manufacturer'),
    model: readField<String>(map, 'DeviceIdentity', 'model'),
    release: readField<String>(map, 'DeviceIdentity', 'release'),
    sdk: readField<int>(map, 'DeviceIdentity', 'sdk'),
    buildId: readField<String>(map, 'DeviceIdentity', 'buildId'),
    abi: readField<String>(map, 'DeviceIdentity', 'abi'),
  );

  /// ADB serial. The only field that identifies the device.
  final String serial;

  /// `ro.product.manufacturer`.
  final String manufacturer;

  /// `ro.product.model`.
  final String model;

  /// `ro.build.version.release` — the marketing version, e.g. `13`.
  final String release;

  /// `ro.build.version.sdk` — the API level.
  ///
  /// Recorded, never compared against a floor: D-03 invented no minimum
  /// Android version, and capability is probed instead (D-05).
  final int sdk;

  /// `ro.build.id`. Changes when the OS build changes, which is what
  /// invalidates a cached capability probe (ADR N2, R-04).
  final String buildId;

  /// `ro.product.cpu.abi` — needed to pick the right renderer APK (D-06).
  final String abi;

  Map<String, Object?> toMap() => <String, Object?>{
    'serial': serial,
    'manufacturer': manufacturer,
    'model': model,
    'release': release,
    'sdk': sdk,
    'buildId': buildId,
    'abi': abi,
  };

  @override
  bool operator ==(Object other) =>
      other is DeviceIdentity &&
      other.serial == serial &&
      other.manufacturer == manufacturer &&
      other.model == model &&
      other.release == release &&
      other.sdk == sdk &&
      other.buildId == buildId &&
      other.abi == abi;

  @override
  int get hashCode =>
      Object.hash(serial, manufacturer, model, release, sdk, buildId, abi);

  @override
  String toString() =>
      'DeviceIdentity($serial, $manufacturer $model, Android $release '
      '(sdk $sdk), build $buildId, $abi)';
}
