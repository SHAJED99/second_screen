// Helpers shared by the native code that builds JSON payloads (ADR D-11).
// Not part of the C ABI: C++ only, never exported.

#ifndef TABBRIDGE_JSON_INTERNAL_H_
#define TABBRIDGE_JSON_INTERNAL_H_

#include <cstdlib>
#include <string>

namespace tabbridge {

// Copies value onto the heap as a null-terminated UTF-8 string for the caller
// to free with tabbridge_free_string. Returns nullptr if allocation fails,
// which the boundary reads as a failure.
char* DuplicateUtf8(const std::string& value);

// Escapes a string for embedding in JSON. Bytes above 0x1F pass through
// unchanged, so valid UTF-8 stays valid.
std::string EscapeJson(const std::string& value);

}  // namespace tabbridge

#endif  // TABBRIDGE_JSON_INTERNAL_H_
