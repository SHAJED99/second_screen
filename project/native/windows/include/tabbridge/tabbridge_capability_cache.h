// BE-06 — the per-device capability cache (R-04, ADR N2).
//
// A capability probe answers a question about the device's OS build, not about
// this connection, so it is asked once per build: a second connect performs no
// re-probe, and DENIED_POLICY stays denied until the build changes.
//
// Keyed by serial and validated against the device's build id (SH-03's
// buildId, ro.build.id) on every read. In memory, for the life of the
// process.
//
// Capabilities cross packed, 4 bits each, in BE-09's order:
//   0-3 uhid   4-7 aoa   8-11 renderer

#ifndef TABBRIDGE_CAPABILITY_CACHE_H_
#define TABBRIDGE_CAPABILITY_CACHE_H_

#include "tabbridge/tabbridge_native.h"

// Returned when adb could not be run, the serial was missing, or an input was
// out of range. Never a valid packing.
#define TABBRIDGE_CACHE_FAILED (-1)

#ifdef __cplusplus
extern "C" {
#endif

// The capabilities of `serial`, from the cache when its entry was made on the
// device's current build, otherwise freshly probed.
//
// A fresh probe is cached only when it reached a verdict: a UHID result of
// UNKNOWN means the device did not answer, and caching that would make "not
// attached" sticky. AOA stays UNKNOWN until BE-05 supplies its probe; the
// renderer is NONE because nothing is probed for it here.
TABBRIDGE_API int32_t tabbridge_read_capabilities(const char* serial);

// Stores capabilities for `serial` as probed on `build_id`, replacing any
// entry. Returns 0, or TABBRIDGE_CACHE_FAILED for a missing serial or build id
// or an out-of-range value.
TABBRIDGE_API int32_t tabbridge_capability_cache_put(const char* serial,
                                                     const char* build_id,
                                                     int32_t uhid, int32_t aoa,
                                                     int32_t renderer);

// How many probes tabbridge_read_capabilities has run since the library
// loaded. Exists so "a second read performs no probe" is checkable rather
// than inferred from timing.
TABBRIDGE_API int32_t tabbridge_capability_probe_count(void);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_CAPABILITY_CACHE_H_
