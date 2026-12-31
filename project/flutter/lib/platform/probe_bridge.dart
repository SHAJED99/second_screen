/// The Dart side of the capability probes (ADR D-05, R-01).
///
/// Probing is native — ADR §4 puts it in the Device layer and D-08 keeps it
/// out of Dart. This file only marshals the call.
library;

import 'dart:ffi';

import '../domain/connection/device_capabilities.dart';
import 'device_bridge.dart' show DeviceBridgeError;
import 'native_json.dart';
import 'native_library.dart';

export 'device_bridge.dart' show DeviceBridgeError;

/// Mirrors `TABBRIDGE_PROBE_FAILED`.
const int _probeFailed = -1;

typedef _ProbeNative = Int32 Function(Pointer<Uint8>);
typedef _ProbeDart = int Function(Pointer<Uint8>);

_ProbeDart? _probeUhid;

_ProbeDart _bindUhid() => _probeUhid ??= openNativeLibrary()
    .lookupFunction<_ProbeNative, _ProbeDart>('tabbridge_probe_uhid');

/// Whether UHID is usable on [serial] (R-01).
///
/// A denial is [UhidCapability.deniedPolicy], never an exception.
/// [UhidCapability.unknown] means the probe did not run — the serial is not
/// attached — and is not a verdict. Throws [DeviceBridgeError] only when adb
/// could not be run.
UhidCapability probeUhid(String serial) {
  final probe = _bindUhid();

  final index = withNativeString(serial, (buffer) => probe(buffer));
  if (index == _probeFailed) {
    throw DeviceBridgeError('probeUhid($serial): adb could not run');
  }
  return UhidCapability.values[index];
}

_ProbeDart? _probeAoa;

typedef _SetDirNative = Void Function(Pointer<Uint8>);
typedef _SetDirDart = void Function(Pointer<Uint8>);

_SetDirDart? _setInfDirectory;

_ProbeDart _bindAoa() => _probeAoa ??= openNativeLibrary()
    .lookupFunction<_ProbeNative, _ProbeDart>('tabbridge_probe_aoa');

/// Whether AOA is usable for [serial] (R-02), probed without taking USB from
/// adb.
///
/// [AoaCapability.unsupported] when the device declares no accessory support;
/// [AoaCapability.noHostDriver] when it does and Windows has no driver for
/// the accessory interface. [AoaCapability.unknown] is no verdict — a Wi-Fi
/// serial, a device that did not answer, or a host driver that could not be
/// ruled out. Never [AoaCapability.available] until TabBridge's signed
/// accessory driver exists (R-18). Throws [DeviceBridgeError] only when adb
/// could not be run.
AoaCapability probeAoa(String serial) {
  final probe = _bindAoa();

  final index = withNativeString(serial, (buffer) => probe(buffer));
  if (index == _probeFailed) {
    throw DeviceBridgeError('probeAoa($serial): adb could not run');
  }
  return AoaCapability.values[index];
}

/// Points the host-driver scan at another directory of .inf files, so tests
/// can plant a package. Null restores `%windir%\INF`.
void setInfDirectory(String? path) {
  final set = _setInfDirectory ??= openNativeLibrary()
      .lookupFunction<_SetDirNative, _SetDirDart>(
        'tabbridge_set_inf_directory',
      );
  if (path == null) {
    set(nullptr);
    return;
  }
  withNativeString(path, (buffer) => set(buffer));
}
