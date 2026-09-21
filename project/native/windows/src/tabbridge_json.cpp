#include "tabbridge/tabbridge_json.h"

#include <cstdio>
#include <cstring>
#include <string>

#include "tabbridge/tabbridge_json_internal.h"

namespace tabbridge {

char* DuplicateUtf8(const std::string& value) {
  // +1 for the terminator the C side relies on.
  const size_t size = value.size() + 1;
  char* copy = static_cast<char*>(std::malloc(size));
  if (copy == nullptr) {
    return nullptr;
  }
  std::memcpy(copy, value.c_str(), size);
  return copy;
}

std::string EscapeJson(const std::string& value) {
  std::string out;
  out.reserve(value.size() + 8);

  for (const unsigned char c : value) {
    switch (c) {
      case '"':
        out += "\\\"";
        break;
      case '\\':
        out += "\\\\";
        break;
      case '\n':
        out += "\\n";
        break;
      case '\r':
        out += "\\r";
        break;
      case '\t':
        out += "\\t";
        break;
      default:
        if (c < 0x20) {
          // Control characters must be escaped. Everything else passes
          // through byte for byte, which keeps valid UTF-8 valid.
          char buffer[8];
          std::snprintf(buffer, sizeof(buffer), "\\u%04x", c);
          out += buffer;
        } else {
          out += static_cast<char>(c);
        }
        break;
    }
  }
  return out;
}

}  // namespace tabbridge

extern "C" void tabbridge_free_string(char* value) {
  // Unconditional free is the documented usage, so NULL must be harmless.
  std::free(value);
}

extern "C" char* tabbridge_alloc_string(int32_t bytes) {
  if (bytes <= 0) {
    return nullptr;
  }
  // Zeroed, so a caller that writes fewer bytes still hands back a terminated
  // string rather than reading past its own data.
  return static_cast<char*>(std::calloc(static_cast<size_t>(bytes), 1));
}

extern "C" char* tabbridge_sample_json(int32_t which) {
  switch (which) {
    case 0:
      return tabbridge::DuplicateUtf8("[]");
    case 1:
      return tabbridge::DuplicateUtf8("{}");
    case 2:
      return tabbridge::DuplicateUtf8(
          "[{\"serial\":\"a\"},{\"serial\":\"b\"}]");
    case 3: {
      // Escaped through EscapeJson so the escaping under test is the escaping
      // the real payloads use. The literals are raw UTF-8 source bytes.
      // Literal breaks matter: "\xC3\x9Fe" would swallow the 'e' into the hex
      // escape, so each escape ends its own string piece.
      const std::string value = tabbridge::EscapeJson(
          "Gr\xC3\xBC\xC3\x9F" "e "        // Grüße
          "\xE8\xAE\xBE\xE5\xA4\x87 "      // 设备
          "\xF0\x9F\x94\x8C"               // U+1F50C
          " \"quoted\" back\\slash");
      return tabbridge::DuplicateUtf8("{\"model\":\"" + value + "\"}");
    }
    case 4:
      return tabbridge::DuplicateUtf8("{not json");
    case 5:
      return tabbridge::DuplicateUtf8("[1,2]");
    case 6:
      return tabbridge::DuplicateUtf8("{\"a\":1}");
    default:
      return nullptr;
  }
}
