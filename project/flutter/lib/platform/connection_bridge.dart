/// INT-01's Dart side: the live connection state of every known device.
///
/// The connection manager is native (ADR §4) — it turns adb and the watcher
/// into D-12/q14 events and applies them. This file only marshals the result.
library;

import 'dart:ffi';

import '../domain/connection/authorisation.dart';
import '../domain/connection/connection_state.dart';
import '../domain/connection/device_capabilities.dart';
import '../domain/connection/reachability.dart';
import '../domain/connection/transport_session.dart';
import 'contract.dart';
import 'native_json.dart';
import 'native_library.dart';

/// One device's axes, and the ADR N5 tag of the last transition it took.
typedef DeviceConnection = ({
  String serial,
  ConnectionState state,
  Recovery recovery,
});

typedef _RefreshNative = Pointer<Uint8> Function();
typedef _RefreshDart = Pointer<Uint8> Function();

_RefreshDart? _refresh;

_RefreshDart _bind() => _refresh ??= openNativeLibrary()
    .lookupFunction<_RefreshNative, _RefreshDart>(
      'tabbridge_connection_refresh',
    );

T _wire<T extends Enum>(Map<String, Object?> map, String key, List<T> values) =>
    enumFromWire(values, key, map[key]! as String);

/// Brings every known device up to date and returns them all, including
/// devices that have left but stay authorised — the R-07 state.
///
/// Mode availability is not here: derive it on demand (ADR N3). Throws
/// [NativeJsonError] when adb could not be run.
List<DeviceConnection> refreshConnections() {
  final entries = consumeNativeJsonList(
    _bind()(),
    context: 'refreshConnections',
  );
  return <DeviceConnection>[
    for (final e in entries)
      (
        serial: e['serial']! as String,
        state: ConnectionState(
          authorisation: _wire(e, 'authorisation', Authorisation.values),
          reachability: _wire(e, 'reachability', Reachability.values),
          transport: _wire(e, 'transport', TransportSession.values),
          capabilities: DeviceCapabilities(
            uhid: _wire(e, 'uhid', UhidCapability.values),
            aoa: _wire(e, 'aoa', AoaCapability.values),
            renderer: _wire(e, 'renderer', RendererCapability.values),
          ),
        ),
        recovery: _wire(e, 'recovery', Recovery.values),
      ),
  ];
}
