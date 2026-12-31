/// BE-10's Dart side: reachability changes (R-07, ADR §5 axis B).
///
/// Watching is native — it runs adb, which D-08 keeps out of Dart. This file
/// only marshals the poll.
library;

import 'dart:ffi';

import '../domain/connection/reachability.dart';
import 'contract.dart';
import 'native_json.dart';
import 'native_library.dart';

/// One device's reachability moving — the payload of SH-04's
/// `reachability.changed`.
typedef ReachabilityChange = ({String serial, Reachability reachability});

typedef _PollNative = Pointer<Uint8> Function();
typedef _PollDart = Pointer<Uint8> Function();

_PollDart? _poll;

_PollDart _bind() => _poll ??= openNativeLibrary()
    .lookupFunction<_PollNative, _PollDart>('tabbridge_reachability_poll');

/// Every reachability change since the previous poll.
///
/// Empty when nothing moved. The first poll reports everything present. A
/// device that has gone appears once as [Reachability.unreachable].
///
/// Throws [NativeJsonError] when adb could not be run; that poll changes
/// nothing, so a failure never reads as every device leaving.
List<ReachabilityChange> pollReachability() {
  final entries = consumeNativeJsonList(_bind()(), context: 'pollReachability');
  return <ReachabilityChange>[
    for (final entry in entries)
      (
        serial: entry['serial']! as String,
        reachability: enumFromWire(
          Reachability.values,
          'Reachability',
          entry['reachability']! as String,
        ),
      ),
  ];
}
