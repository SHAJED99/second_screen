#include "tabbridge/tabbridge_reachability.h"

#include <map>
#include <mutex>
#include <string>

#include "tabbridge/tabbridge_adb_internal.h"
#include "tabbridge/tabbridge_json_internal.h"
#include "tabbridge/tabbridge_reachability_internal.h"

namespace {

// Dart `Reachability` names — SH-04 carries enums by name.
constexpr char kUnreachable[] = "unreachable";
constexpr char kUsbPresent[] = "usbPresent";
constexpr char kDiscoverable[] = "discoverable";
constexpr char kReachable[] = "reachable";

std::mutex g_mutex;
std::map<std::string, std::string> g_last;

// adb addresses an mDNS-discovered device as "<instance>.<service type>", so a
// sighting is keyed the same way and lines up with `adb devices`.
//
// `adb mdns services` prints one "instance<TAB>type<TAB>address" per service.
// Older builds end the type with a dot; the serial never does.
void AddSightings(const std::string& output,
                  std::map<std::string, std::string>* now) {
  size_t start = 0;
  while (start < output.size()) {
    size_t end = output.find('\n', start);
    if (end == std::string::npos) {
      end = output.size();
    }
    const std::string line = output.substr(start, end - start);
    start = end + 1;

    const size_t first = line.find('\t');
    if (first == std::string::npos) {
      continue;
    }
    const size_t second = line.find('\t', first + 1);
    std::string type = line.substr(
        first + 1, second == std::string::npos ? std::string::npos
                                               : second - first - 1);
    while (!type.empty() &&
           (type.back() == '.' || type.back() == '\r' || type.back() == ' ')) {
      type.pop_back();
    }
    if (type.rfind("_adb", 0) != 0) {
      continue;
    }

    const std::string serial = line.substr(0, first) + "." + type;
    // A sighting never downgrades a device already seen on a transport.
    now->emplace(serial, kDiscoverable);
  }
}

}  // namespace

namespace tabbridge {

bool PollReachabilityChanges(ReachabilityChanges* changes, DeviceStates* states) {
  changes->clear();
  states->clear();
  std::string listing;
  if (!RunAdb("devices", &listing)) {
    return false;
  }

  *states = ParseDeviceStates(listing);
  std::map<std::string, std::string> now;
  for (const auto& entry : *states) {
    if (!IsWirelessSerial(entry.first)) {
      now[entry.first] = kUsbPresent;
    } else if (entry.second.rfind("device", 0) == 0) {
      now[entry.first] = kReachable;
    }
  }

  // No mDNS answer is no sightings, not a failure: discovery can be off.
  std::string services;
  if (RunAdb("mdns services", &services)) {
    AddSightings(services, &now);
  }

  std::lock_guard<std::mutex> lock(g_mutex);
  for (const auto& entry : now) {
    const auto previous = g_last.find(entry.first);
    if (previous == g_last.end() || previous->second != entry.second) {
      changes->emplace_back(entry.first, entry.second);
    }
  }
  for (const auto& entry : g_last) {
    if (now.find(entry.first) == now.end()) {
      changes->emplace_back(entry.first, kUnreachable);
    }
  }
  g_last = now;
  return true;
}

}  // namespace tabbridge

extern "C" char* tabbridge_reachability_poll(void) {
  tabbridge::ReachabilityChanges changes;
  tabbridge::DeviceStates states;
  if (!tabbridge::PollReachabilityChanges(&changes, &states)) {
    return nullptr;
  }

  std::string json = "[";
  for (const auto& change : changes) {
    if (json.size() > 1) {
      json += ",";
    }
    json += "{\"serial\":\"" + tabbridge::EscapeJson(change.first) +
            "\",\"reachability\":\"" + change.second + "\"}";
  }
  json += "]";
  return tabbridge::DuplicateUtf8(json);
}
