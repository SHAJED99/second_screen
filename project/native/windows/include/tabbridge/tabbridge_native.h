// TabBridge native boundary — Windows.
//
// OPS-03 scope: prove that a call crosses Dart -> native -> Dart.
// Exactly one no-op symbol lives here. No domain types, no device, display,
// input or transport logic. See project/native/README.md.
//
// This is NOT the platform contract; SH-04 defines that separately.

#ifndef TABBRIDGE_NATIVE_H_
#define TABBRIDGE_NATIVE_H_

#include <stdint.h>

#if defined(_WIN32)
#if defined(TABBRIDGE_NATIVE_BUILDING)
#define TABBRIDGE_API __declspec(dllexport)
#else
#define TABBRIDGE_API __declspec(dllimport)
#endif
#else
#define TABBRIDGE_API
#endif

#ifdef __cplusplus
extern "C" {
#endif

// The sentinel tabbridge_probe() returns. Chosen to be recognisable in a
// failure message and impossible to produce by accident from a null call.
#define TABBRIDGE_PROBE_OK 0x7AB0

// No-op boundary check. Takes nothing, touches nothing, returns the sentinel.
// Its only purpose is to demonstrate the FFI socket is wired.
TABBRIDGE_API int32_t tabbridge_probe(void);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_NATIVE_H_
