#include "tabbridge/tabbridge_capability_cache.h"

#include <atomic>
#include <map>
#include <mutex>
#include <string>

#include "tabbridge/tabbridge_adb_internal.h"
#include "tabbridge/tabbridge_capability.h"
#include "tabbridge/tabbridge_probe.h"

namespace {

struct Entry {
  std::string build_id;
  int32_t uhid;
  int32_t aoa;
  int32_t renderer;
};

// FFI calls can arrive from more than one isolate, so the map is guarded.
std::mutex g_mutex;
std::map<std::string, Entry> g_entries;
std::atomic<int32_t> g_probes{0};

int32_t Pack(const Entry& entry) {
  return entry.uhid | (entry.aoa << 4) | (entry.renderer << 8);
}

// The device's build id as it reports it now, or empty if it did not answer.
std::string CurrentBuildId(const std::string& serial) {
  std::string output;
  if (!tabbridge::RunAdb(
          tabbridge::SerialArgument(serial) + " shell getprop ro.build.id",
          &output)) {
    return std::string();
  }
  // getprop ends its one line with a newline; the value itself is verbatim.
  while (!output.empty() && (output.back() == '\n' || output.back() == '\r')) {
    output.pop_back();
  }
  // adb's own complaint ("error: device ... not found") is not a build id.
  if (output.rfind("error:", 0) == 0) {
    return std::string();
  }
  return output;
}

}  // namespace

extern "C" int32_t tabbridge_read_capabilities(const char* serial) {
  if (serial == nullptr || serial[0] == 0) {
    return TABBRIDGE_CACHE_FAILED;
  }

  const std::string build_id = CurrentBuildId(serial);
  if (!build_id.empty()) {
    std::lock_guard<std::mutex> lock(g_mutex);
    const auto found = g_entries.find(serial);
    if (found != g_entries.end() && found->second.build_id == build_id) {
      return Pack(found->second);
    }
  }

  ++g_probes;
  const int32_t uhid = tabbridge_probe_uhid(serial);
  if (uhid == TABBRIDGE_PROBE_FAILED) {
    return TABBRIDGE_CACHE_FAILED;
  }

  const int32_t aoa = tabbridge_probe_aoa(serial);
  if (aoa == TABBRIDGE_PROBE_FAILED) {
    return TABBRIDGE_CACHE_FAILED;
  }

  const Entry entry{build_id, uhid, aoa, TABBRIDGE_RENDERER_NONE};
  if (uhid != TABBRIDGE_UHID_UNKNOWN && !build_id.empty()) {
    std::lock_guard<std::mutex> lock(g_mutex);
    g_entries[serial] = entry;
  }
  return Pack(entry);
}

extern "C" int32_t tabbridge_capability_cache_put(const char* serial,
                                                  const char* build_id,
                                                  int32_t uhid, int32_t aoa,
                                                  int32_t renderer) {
  if (serial == nullptr || serial[0] == 0 || build_id == nullptr ||
      build_id[0] == 0 || uhid < TABBRIDGE_UHID_UNKNOWN ||
      uhid > TABBRIDGE_UHID_DENIED_POLICY || aoa < TABBRIDGE_AOA_UNKNOWN ||
      aoa > TABBRIDGE_AOA_UNSUPPORTED || renderer < TABBRIDGE_RENDERER_NONE ||
      renderer > TABBRIDGE_RENDERER_APK) {
    return TABBRIDGE_CACHE_FAILED;
  }

  std::lock_guard<std::mutex> lock(g_mutex);
  g_entries[serial] = Entry{build_id, uhid, aoa, renderer};
  return 0;
}

extern "C" int32_t tabbridge_capability_probe_count(void) {
  return g_probes.load();
}
