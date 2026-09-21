/// BE-07's Dart side: the D-05 Mode 2 path choice (R-03).
///
/// The rule is native — ADR §4 puts capability work in the Device layer, and
/// D-08 keeps it out of Dart. This file only marshals the call.
library;

import 'dart:ffi';

import '../domain/connection/device_capabilities.dart';
import '../domain/connection/mode2_path.dart';
import '../domain/connection/mode2_selection.dart';
import '../domain/connection/transport_session.dart';
import '../domain/connection/unavailability_reason.dart';
import 'native_library.dart';

/// Mirrors `TABBRIDGE_REASON_NONE`.
const int _reasonNone = 0xFF;

/// Mirrors `TABBRIDGE_CAPABILITY_INVALID_INPUT`.
const int _invalidInput = -1;

typedef _SelectNative = Int32 Function(Int32, Int32, Int32);
typedef _SelectDart = int Function(int, int, int);

_SelectDart? _select;

_SelectDart _bind() => _select ??= openNativeLibrary()
    .lookupFunction<_SelectNative, _SelectDart>('tabbridge_select_mode2_path');

/// Thrown when the native side rejects the inputs.
class CapabilityBridgeError implements Exception {
  CapabilityBridgeError(this.message);

  final String message;

  @override
  String toString() => 'CapabilityBridgeError: $message';
}

/// Applies the D-05 rule to [capabilities] on [transport].
///
/// Enum values cross as their declaration index; tabbridge_capability.h
/// mirrors that order and a test pins the two together.
Mode2Selection selectMode2Path(
  DeviceCapabilities capabilities,
  TransportSession transport,
) {
  final packed = _bind()(
    capabilities.uhid.index,
    capabilities.aoa.index,
    transport.index,
  );

  if (packed == _invalidInput) {
    throw CapabilityBridgeError(
      'native rejected uhid=${capabilities.uhid.name} '
      'aoa=${capabilities.aoa.name} transport=${transport.name}',
    );
  }

  final path = Mode2Path.values[packed & 0xFF];
  final reasonCode = (packed >> 8) & 0xFF;

  if (reasonCode == _reasonNone) {
    return Mode2Selection.path(path);
  }
  return Mode2Selection.unavailable(UnavailabilityReason.values[reasonCode]);
}
