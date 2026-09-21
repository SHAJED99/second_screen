/// BE-07's Dart side: the D-05 Mode 2 path choice (R-03).
///
/// The rule is native — ADR §4 puts capability work in the Device layer, and
/// D-08 keeps it out of Dart. This file only marshals the call.
library;

import 'dart:ffi';

import '../domain/connection/authorisation.dart';
import '../domain/connection/connection_state.dart';
import '../domain/connection/device_capabilities.dart';
import '../domain/connection/mode2_path.dart';
import '../domain/connection/mode2_selection.dart';
import '../domain/connection/mode_availability.dart';
import '../domain/connection/reachability.dart';
import '../domain/connection/host_capabilities.dart';
import '../domain/connection/transport_session.dart';
import '../domain/connection/unavailability_reason.dart';
import 'native_library.dart';

/// Mirrors `TABBRIDGE_REASON_NONE`.
const int _reasonNone = 0xFF;

/// Mirrors `TABBRIDGE_CAPABILITY_INVALID_INPUT`.
const int _invalidInput = -1;

typedef _SelectNative = Int32 Function(Int32, Int32, Int32);
typedef _SelectDart = int Function(int, int, int);

typedef _DeriveNative = Int64 Function(Int32, Int32, Int32, Int32, Int32);
typedef _DeriveDart = int Function(int, int, int, int, int);

typedef _ApplyNative =
    Int64 Function(Int32, Int32, Int32, Int32, Int32, Int32, Int32, Int32);
typedef _ApplyDart = int Function(int, int, int, int, int, int, int, int);

_SelectDart? _select;
_DeriveDart? _derive;
_ApplyDart? _apply;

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

_DeriveDart _bindDerive() =>
    _derive ??= openNativeLibrary().lookupFunction<_DeriveNative, _DeriveDart>(
      'tabbridge_derive_availability',
    );

/// Derives whether each mode can run, and every reason it cannot (R-05, R-06).
///
/// ADR N3: derived on every call, never stored. There is deliberately no
/// setter and no cache here — a persisted availability field is exactly what
/// R-05 forbids.
ModeAvailability deriveModeAvailability({
  required DeviceCapabilities capabilities,
  required HostCapabilities host,
  required TransportSession transport,
}) {
  final packed = _bindDerive()(
    capabilities.uhid.index,
    capabilities.aoa.index,
    capabilities.renderer.index,
    host.displayDriver.index,
    transport.index,
  );

  if (packed == _invalidInput) {
    throw CapabilityBridgeError(
      'native rejected uhid=${capabilities.uhid.name} '
      'aoa=${capabilities.aoa.name} renderer=${capabilities.renderer.name} '
      'displayDriver=${host.displayDriver.name} transport=${transport.name}',
    );
  }

  return ModeAvailability(
    mode1: packed & 1 != 0,
    mode2: packed & 2 != 0,
    reasons: <UnavailabilityReason>{
      for (final reason in UnavailabilityReason.values)
        if (packed & (1 << (reason.index + 8)) != 0) reason,
    },
  );
}

_ApplyDart _bindApply() =>
    _apply ??= openNativeLibrary().lookupFunction<_ApplyNative, _ApplyDart>(
      'tabbridge_apply_connection_event',
    );

int _nibble(int packed, int index) => (packed >> (index * 4)) & 0xF;

/// Applies one [event] to [state] (R-07, ADR N1/N5).
///
/// The host's display driver is passed through unchanged — no device event
/// installs or removes it — and input capture is not passed at all, being a
/// property of the Windows install.
ConnectionTransition applyConnectionEvent(
  ConnectionState state,
  ConnectionEvent event, {
  DisplayDriverCapability displayDriver = DisplayDriverCapability.absent,
}) {
  final packed = _bindApply()(
    state.authorisation.index,
    state.reachability.index,
    state.transport.index,
    state.capabilities.uhid.index,
    state.capabilities.aoa.index,
    state.capabilities.renderer.index,
    displayDriver.index,
    event.index,
  );

  if (packed == _invalidInput) {
    throw CapabilityBridgeError('native rejected $state on ${event.name}');
  }

  return ConnectionTransition(
    state: ConnectionState(
      authorisation: Authorisation.values[_nibble(packed, 0)],
      reachability: Reachability.values[_nibble(packed, 1)],
      transport: TransportSession.values[_nibble(packed, 2)],
      capabilities: DeviceCapabilities(
        uhid: UhidCapability.values[_nibble(packed, 3)],
        aoa: AoaCapability.values[_nibble(packed, 4)],
        renderer: RendererCapability.values[_nibble(packed, 5)],
      ),
    ),
    recovery: Recovery.values[_nibble(packed, 7)],
  );
}
