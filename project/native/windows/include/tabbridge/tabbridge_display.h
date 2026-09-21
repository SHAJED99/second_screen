// BE-12 — aspect-locked resolution options (R-15).
//
// ADR §4 puts "aspect-locked resolutions" in the native Display layer, so the
// generation lives here and Dart only renders what comes back.
//
// R-15/R-16: there is no entry point here that accepts an arbitrary width and
// height. The only way to get a resolution is to ask for the options derived
// from the device's native geometry, which is what keeps the ratio locked.

#ifndef TABBRIDGE_DISPLAY_H_
#define TABBRIDGE_DISPLAY_H_

#include <stdint.h>

#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
extern "C" {
#endif

// Upper bound on options returned, so callers can size anything statically.
#define TABBRIDGE_RESOLUTION_MAX_OPTIONS 6

// Returned instead of a count when the native geometry is not usable.
#define TABBRIDGE_RESOLUTION_INVALID_METRICS (-1)

// How many aspect-locked options exist for a display of this native size.
// Returns TABBRIDGE_RESOLUTION_INVALID_METRICS if the geometry is unusable.
TABBRIDGE_API int32_t tabbridge_resolution_option_count(int32_t native_width,
                                                        int32_t native_height);

// The option at `index`, largest first; index 0 is always the device's own
// resolution. Width and height are packed into one value — width in the high
// 32 bits, height in the low 32 — so no caller has to allocate a buffer.
//
// Returns TABBRIDGE_RESOLUTION_INVALID_METRICS if the geometry is unusable or
// index is out of range.
TABBRIDGE_API int64_t tabbridge_resolution_option(int32_t native_width,
                                                  int32_t native_height,
                                                  int32_t index);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_DISPLAY_H_
