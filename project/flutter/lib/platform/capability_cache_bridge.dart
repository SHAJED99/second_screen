/// BE-06's Dart side: the per-device capability cache (R-04, ADR N2).
///
/// The cache and the probes behind it are native; this file only marshals.
library;

import 'dart:ffi';

import '../domain/connection/device_capabilities.dart';
import 'device_bridge.dart' show DeviceBridgeError;
import 'native_json.dart';
import 'native_library.dart';

export 'device_bridge.dart' show DeviceBridgeError;

/// Mirrors `TABBRIDGE_CACHE_FAILED`.
const int _cacheFailed = -1;

typedef _ReadNative = Int32 Function(Pointer<Uint8>);
typedef _ReadDart = int Function(Pointer<Uint8>);

typedef _PutNative =
    Int32 Function(Pointer<Uint8>, Pointer<Uint8>, Int32, Int32, Int32);
typedef _PutDart = int Function(Pointer<Uint8>, Pointer<Uint8>, int, int, int);

typedef _CountNative = Int32 Function();
typedef _CountDart = int Function();

_ReadDart? _read;
_PutDart? _put;
_CountDart? _count;

void _bind() {
  if (_read != null) return;
  final library = openNativeLibrary();
  _read = library.lookupFunction<_ReadNative, _ReadDart>(
    'tabbridge_read_capabilities',
  );
  _put = library.lookupFunction<_PutNative, _PutDart>(
    'tabbridge_capability_cache_put',
  );
  _count = library.lookupFunction<_CountNative, _CountDart>(
    'tabbridge_capability_probe_count',
  );
}

/// The capabilities of [serial] — cached when the entry was made on the
/// device's current build, otherwise probed (R-04).
///
/// Throws [DeviceBridgeError] only when adb could not be run.
DeviceCapabilities readCapabilities(String serial) {
  _bind();

  final packed = withNativeString(serial, (buffer) => _read!(buffer));
  if (packed == _cacheFailed) {
    throw DeviceBridgeError('readCapabilities($serial): adb could not run');
  }
  // 4 bits each, in BE-09's order — see tabbridge_capability_cache.h.
  return DeviceCapabilities(
    uhid: UhidCapability.values[packed & 0xF],
    aoa: AoaCapability.values[(packed >> 4) & 0xF],
    renderer: RendererCapability.values[(packed >> 8) & 0xF],
  );
}

/// Stores [capabilities] for [serial] as probed on [buildId], replacing any
/// entry.
void cacheCapabilities(
  String serial,
  String buildId,
  DeviceCapabilities capabilities,
) {
  _bind();

  final result = withNativeString(
    serial,
    (s) => withNativeString(
      buildId,
      (b) => _put!(
        s,
        b,
        capabilities.uhid.index,
        capabilities.aoa.index,
        capabilities.renderer.index,
      ),
    ),
  );
  if (result == _cacheFailed) {
    throw DeviceBridgeError(
      'cacheCapabilities($serial): rejected — empty serial or build id',
    );
  }
}

/// Probes [readCapabilities] has run since the library loaded.
int capabilityProbeCount() {
  _bind();
  return _count!();
}
