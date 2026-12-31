// INT-01 — the structured-data boundary (ADR D-11).
//
// Scalars cross as packed ints (see tabbridge_capability.h). Anything with a
// variable shape — a device list, a record with strings — crosses as a
// UTF-8 JSON string, because the packed ABI cannot hold one.
//
// The contract, in full:
//
//   * Encoding is UTF-8, null-terminated. Never UTF-16, never length-prefixed.
//   * Native allocates; **the caller frees**, with tabbridge_free_string.
//   * NULL means the call failed. NULL is never a valid payload, so an empty
//     result is "[]" or "{}".
//   * Field names are SH-04's. JSON is that schema's wire form, not a new one.
//
// Every function returning a string is declared beside its free function, so a
// leak would have to be written past an adjacent reminder.

#ifndef TABBRIDGE_JSON_H_
#define TABBRIDGE_JSON_H_

#include <stdint.h>

#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
extern "C" {
#endif

// Releases a string returned by any tabbridge_* function.
//
// Safe to call with NULL, so a caller can free unconditionally after a failed
// call without branching. Calling it twice on the same pointer is not safe.
TABBRIDGE_API void tabbridge_free_string(char* value);

// Allocates `bytes` of zeroed memory for the caller to fill with a UTF-8,
// null-terminated string and pass back in.
//
// The inbound half of D-11: Dart has no native allocator, so native provides
// one. The caller fills it, passes it to a tabbridge_* function that copies
// what it needs, then frees it with tabbridge_free_string. The same allocator
// on both sides means nothing can be freed by the wrong one.
//
// Returns NULL if bytes is not positive or allocation fails.
TABBRIDGE_API char* tabbridge_alloc_string(int32_t bytes);

// Returns a fixed sample payload, so the D-11 rules — UTF-8, allocate/free
// ownership, and the NULL-means-failure convention — can be exercised without
// a device attached. The caller frees it like any other returned string.
//
//   0  []                      empty list
//   1  {}                      empty object
//   2  [{...},{...}]           a list of objects
//   3  {...}                   multi-byte UTF-8 and escapes
//   4  {not json               malformed, on purpose
//   5  [1,2]                   an array of scalars, not objects
//   6  {"a":1}                 an object where a list is expected
//
// Any other index returns NULL, which is the failure convention itself.
TABBRIDGE_API char* tabbridge_sample_json(int32_t which);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_JSON_H_
