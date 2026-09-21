/// BE-01's Dart side: device discovery (R-01).
///
/// Discovery runs adb, which is native by D-08 — Dart never spawns a process.
/// This file marshals the call and parses the JSON D-11 defines.
library;

import 'dart:ffi';

import '../domain/device/device_identity.dart';
import 'native_json.dart';
import 'native_library.dart';

typedef _ListNative = Pointer<Uint8> Function();
typedef _ListDart = Pointer<Uint8> Function();

typedef _SetPathNative = Void Function(Pointer<Uint8>);
typedef _SetPathDart = void Function(Pointer<Uint8>);

typedef _GetPathNative = Pointer<Uint8> Function();
typedef _GetPathDart = Pointer<Uint8> Function();

_ListDart? _list;
_SetPathDart? _setPath;
_GetPathDart? _getPath;

void _bind() {
  if (_list != null) return;
  final library = openNativeLibrary();
  _list = library.lookupFunction<_ListNative, _ListDart>(
    'tabbridge_list_devices',
  );
  _setPath = library.lookupFunction<_SetPathNative, _SetPathDart>(
    'tabbridge_set_adb_path',
  );
  _getPath = library.lookupFunction<_GetPathNative, _GetPathDart>(
    'tabbridge_get_adb_path',
  );
}

/// Where the native side will look for adb.
///
/// Resolved natively, so this reflects the bundled path (ADB-BIN) rather than
/// anything Dart guesses.
String adbPath() {
  _bind();
  return consumeNativeString(_getPath!(), context: 'adbPath');
}

/// Points the device layer at a specific adb executable.
///
/// The packaged app never needs this — adb ships beside it (ADB-BIN). It
/// exists so tests can use the fetched vendor copy, and so the ADB dependency
/// stays replaceable without a caller knowing.
///
/// Passing null restores the default.
void setAdbPath(String? path) {
  _bind();

  if (path == null) {
    _setPath!(nullptr);
    return;
  }
  withNativeString(path, (buffer) => _setPath!(buffer));
}

/// Every attached device (R-01).
///
/// Returns an empty list when nothing is attached — that is a normal answer,
/// not an error. Throws [NativeJsonError] only when adb could not be run.
List<DeviceIdentity> listDevices() {
  _bind();

  final entries = consumeNativeJsonList(_list!(), context: 'listDevices');
  return <DeviceIdentity>[
    for (final entry in entries) DeviceIdentity.fromMap(entry),
  ];
}
