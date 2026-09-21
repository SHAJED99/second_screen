// BE-01 — device discovery over adb (R-01).
//
// TabBridge drives devices through the bundled Platform-Tools adb (ADB-BIN);
// it is never taken from PATH and the user never installs it. Everything that
// knows adb exists lives behind this header, so the dependency can be replaced
// without touching a caller.
//
// Results cross as JSON per ADR D-11: an array of DeviceIdentity objects using
// SH-04's field names. NULL means the call failed; an empty result is "[]".

#ifndef TABBRIDGE_DEVICE_H_
#define TABBRIDGE_DEVICE_H_

#include "tabbridge/tabbridge_json.h"
#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
extern "C" {
#endif

// Points the device layer at an adb executable.
//
// Exists so tests can use the fetched vendor copy, and so packaging can place
// adb wherever it likes without this code knowing. Pass NULL to fall back to
// the default: "adb\adb.exe" beside the running executable.
//
// The path is copied; the caller keeps ownership of its own buffer.
TABBRIDGE_API void tabbridge_set_adb_path(const char* path);

// The adb path currently in use, resolved. Caller frees with
// tabbridge_free_string. Never NULL.
TABBRIDGE_API char* tabbridge_get_adb_path(void);

// Every attached device, as a JSON array of objects:
//
//   [{"serial":"...","manufacturer":"...","model":"...","release":"...",
//     "sdk":33,"buildId":"...","abi":"..."}]
//
// Strings are exactly what the device reported — D-02/D-05 forbid matching
// them against an OEM list, and D-03 forbids a version floor, so nothing here
// normalises, filters or judges them.
//
// With no device attached this returns "[]", not NULL and not an error: R-01
// treats "nothing connected" as a normal answer. NULL means adb itself could
// not be run.
//
// Caller frees with tabbridge_free_string.
TABBRIDGE_API char* tabbridge_list_devices(void);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_DEVICE_H_
