// OPS-03 — minimal proof that the native socket is wired.
//
// This is NOT the platform contract. SH-04 defines the real method/event
// schema; this file exists only to demonstrate Dart -> native -> Dart and
// must stay free of domain types, device state and transport logic.
//
// Uses `dart:ffi` from the SDK only — no package dependency is needed for a
// boundary this small.

import 'dart:ffi';

import 'native_library.dart';

export 'native_library.dart' show NativeBridgeUnavailable;

/// Sentinel returned by the native `tabbridge_probe`.
/// Mirrors `TABBRIDGE_PROBE_OK` in tabbridge_native.h.
const int kTabBridgeProbeOk = 0x7AB0;

typedef _ProbeNative = Int32 Function();
typedef _ProbeDart = int Function();

/// The one no-op call across the boundary.
class NativeBridge {
  NativeBridge._(this._probe);

  final _ProbeDart _probe;

  static NativeBridge? _instance;

  /// Opens the native library and binds the probe symbol.
  /// Throws [NativeBridgeUnavailable] if it cannot be found.
  static NativeBridge open() => _instance ??= NativeBridge._(
    openNativeLibrary().lookupFunction<_ProbeNative, _ProbeDart>(
      'tabbridge_probe',
    ),
  );

  /// Calls across the boundary. Returns [kTabBridgeProbeOk] when wired.
  int probe() => _probe();
}
