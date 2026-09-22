#include "tabbridge/tabbridge_probe.h"

#include <string>

#include "tabbridge/tabbridge_adb_internal.h"
#include "tabbridge/tabbridge_capability.h"

namespace {

// Printed by the device's shell, so an answer is told apart from adb's own
// errors ("device not found") by content, not by exit code — adb does not
// reliably forward the remote exit status on every version.
constexpr char kOpened[] = "TB_UHID_OPEN";
constexpr char kDenied[] = "TB_UHID_DENIED";

// `<>` opens read-write, which is what injection needs; a read-only open could
// pass where the real use would fail. The descriptor closes when `true` exits.
constexpr char kUhidProbe[] =
    " shell \"true 3<>/dev/uhid && echo TB_UHID_OPEN || echo TB_UHID_DENIED\"";

}  // namespace

extern "C" int32_t tabbridge_probe_uhid(const char* serial) {
  if (serial == nullptr || serial[0] == 0) {
    return TABBRIDGE_PROBE_FAILED;
  }

  std::string output;
  if (!tabbridge::RunAdb(tabbridge::SerialArgument(serial) + kUhidProbe,
                         &output)) {
    return TABBRIDGE_PROBE_FAILED;
  }

  if (output.find(kOpened) != std::string::npos) {
    return TABBRIDGE_UHID_AVAILABLE;
  }
  if (output.find(kDenied) != std::string::npos) {
    // SELinux denial, or no /dev/uhid at all. Either way the shell cannot
    // reach UHID on this build, which is exactly what DENIED_POLICY caches.
    return TABBRIDGE_UHID_DENIED_POLICY;
  }
  return TABBRIDGE_UHID_UNKNOWN;
}
