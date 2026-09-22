/// BE-11's Dart side: APK install, verify and remove (R-08, R-09, ADR D-06).
///
/// adb does the work natively (D-08). This file marshals the calls and gives
/// the results the shapes SH-04 left to this task: `apk.install`,
/// `apk.isInstalled` and `apk.remove`.
library;

import 'dart:ffi';

import 'device_bridge.dart' show DeviceBridgeError;
import 'native_json.dart';
import 'native_library.dart';

export 'device_bridge.dart' show DeviceBridgeError;

/// Mirrors `TABBRIDGE_APK_FAILED`.
const int _apkFailed = -1;

/// The outcome of [installApk]: installed, or failed with a reason.
sealed class ApkInstallResult {
  const ApkInstallResult();
}

/// Android accepted the APK.
class ApkInstalled extends ApkInstallResult {
  const ApkInstalled();

  @override
  bool operator ==(Object other) => other is ApkInstalled;

  @override
  int get hashCode => (ApkInstalled).hashCode;

  @override
  String toString() => 'ApkInstalled()';
}

/// Android or adb refused the APK.
class ApkInstallFailed extends ApkInstallResult {
  const ApkInstallFailed(this.reason);

  /// Android's failure code, such as `INSTALL_FAILED_VERSION_DOWNGRADE`, or
  /// adb's own message when Android gave none. Verbatim.
  final String reason;

  @override
  String toString() => 'ApkInstallFailed($reason)';
}

/// An installed package's version, as the device reports it.
typedef ApkVersion = ({String versionName, int versionCode});

typedef _InstallNative =
    Pointer<Uint8> Function(Pointer<Uint8>, Pointer<Uint8>);
typedef _InstallDart = Pointer<Uint8> Function(Pointer<Uint8>, Pointer<Uint8>);

typedef _RemoveNative = Int32 Function(Pointer<Uint8>, Pointer<Uint8>);
typedef _RemoveDart = int Function(Pointer<Uint8>, Pointer<Uint8>);

_InstallDart? _install;
_InstallDart? _version;
_RemoveDart? _remove;

void _bind() {
  if (_install != null) return;
  final library = openNativeLibrary();
  _install = library.lookupFunction<_InstallNative, _InstallDart>(
    'tabbridge_apk_install',
  );
  _version = library.lookupFunction<_InstallNative, _InstallDart>(
    'tabbridge_apk_installed_version',
  );
  _remove = library.lookupFunction<_RemoveNative, _RemoveDart>(
    'tabbridge_apk_remove',
  );
}

T _withTwo<T>(
  String a,
  String b,
  T Function(Pointer<Uint8>, Pointer<Uint8>) f,
) => withNativeString(a, (pa) => withNativeString(b, (pb) => f(pa, pb)));

Map<String, Object?> _object(Object? decoded, String context) {
  if (decoded is! Map<String, Object?>) {
    throw NativeJsonError(
      '$context: expected a JSON object, got ${decoded.runtimeType}',
    );
  }
  return decoded;
}

/// Installs the APK at [apkPath] on [serial], replacing an installed copy
/// (R-08).
///
/// A refusal is an [ApkInstallFailed], not an exception. Throws
/// [NativeJsonError] only when adb could not be run.
ApkInstallResult installApk(String serial, String apkPath) {
  _bind();

  final result = _object(
    _withTwo(
      serial,
      apkPath,
      (s, p) => consumeNativeJson(_install!(s, p), context: 'installApk'),
    ),
    'installApk',
  );
  return result['installed'] == true
      ? const ApkInstalled()
      : ApkInstallFailed(result['reason'] as String? ?? '');
}

/// The installed version of [package] on [serial], or null when it is not
/// installed — SH-04's `apk.isInstalled`, with the version it reports.
///
/// Throws [NativeJsonError] when adb could not be run, the device did not
/// answer, or [package] is not a valid package name.
ApkVersion? installedApkVersion(String serial, String package) {
  _bind();

  final result = _object(
    _withTwo(
      serial,
      package,
      (s, p) =>
          consumeNativeJson(_version!(s, p), context: 'installedApkVersion'),
    ),
    'installedApkVersion',
  );
  if (result['installed'] != true) return null;
  return (
    versionName: result['versionName']! as String,
    versionCode: result['versionCode']! as int,
  );
}

/// Removes [package] from [serial] (R-09). True when it was removed; false
/// when it was not — refused, not installed, or the device did not answer.
///
/// Throws [DeviceBridgeError] when adb could not be run or [package] is not a
/// valid package name.
bool removeApk(String serial, String package) {
  _bind();

  final result = _withTwo(serial, package, (s, p) => _remove!(s, p));
  if (result == _apkFailed) {
    throw DeviceBridgeError('removeApk($serial, $package): rejected');
  }
  return result == 1;
}
