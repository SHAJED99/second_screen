#include "tabbridge/tabbridge_connection_manager.h"

#include <map>
#include <mutex>
#include <string>

#include "tabbridge/tabbridge_adb_internal.h"
#include "tabbridge/tabbridge_capability.h"
#include "tabbridge/tabbridge_capability_cache.h"
#include "tabbridge/tabbridge_json_internal.h"
#include "tabbridge/tabbridge_reachability_internal.h"

namespace {

struct Device {
  int32_t authorisation = TABBRIDGE_AUTH_UNKNOWN;
  int32_t reachability = TABBRIDGE_REACH_UNREACHABLE;
  int32_t transport = TABBRIDGE_TRANSPORT_NONE;
  int32_t uhid = TABBRIDGE_UHID_UNKNOWN;
  int32_t aoa = TABBRIDGE_AOA_UNKNOWN;
  int32_t renderer = TABBRIDGE_RENDERER_NONE;
  int32_t recovery = TABBRIDGE_RECOVERY_AUTO;
};

// Dart enum names, in declaration order — SH-04 carries enums by name, and
// the index is the TABBRIDGE_* value.
const char* const kAuthorisation[] = {"unknown",  "unauthorised", "authUsb",
                                      "authWifi", "authBoth",     "revoked"};
const char* const kReachability[] = {"unreachable", "usbPresent",
                                     "discoverable", "reachable"};
const char* const kTransport[] = {"none", "connecting", "usb",
                                  "wifi", "both",       "failed"};
const char* const kUhid[] = {"unknown", "available", "deniedPolicy"};
const char* const kAoa[] = {"unknown", "available", "noHostDriver",
                            "unsupported"};
const char* const kRenderer[] = {"none", "apk"};
const char* const kRecovery[] = {"auto", "needsUser"};

std::mutex g_mutex;
std::map<std::string, Device> g_devices;

// No device event installs or removes the host's display driver, and none is
// built yet (D-09), so the machine is always told it is absent.
void Apply(Device* d, int32_t event) {
  const int64_t packed = tabbridge_apply_connection_event(
      d->authorisation, d->reachability, d->transport, d->uhid, d->aoa,
      d->renderer, TABBRIDGE_DISPLAY_DRIVER_ABSENT, event);
  if (packed == TABBRIDGE_CAPABILITY_INVALID_INPUT) {
    return;
  }
  const auto nibble = [packed](int index) {
    return static_cast<int32_t>((packed >> (index * 4)) & 0xF);
  };
  d->authorisation = nibble(0);
  d->reachability = nibble(1);
  d->transport = nibble(2);
  d->uhid = nibble(3);
  d->aoa = nibble(4);
  d->renderer = nibble(5);
  d->recovery = nibble(7);
}

int32_t EventForReachability(const std::string& serial,
                             const std::string& value) {
  if (value == "usbPresent") return TABBRIDGE_EVENT_USB_ATTACHED;
  if (value == "discoverable") return TABBRIDGE_EVENT_MDNS_SEEN;
  if (value == "reachable") return TABBRIDGE_EVENT_WIFI_CONNECTED;
  return tabbridge::IsWirelessSerial(serial) ? TABBRIDGE_EVENT_WIFI_LOST
                                             : TABBRIDGE_EVENT_USB_DETACHED;
}

bool Live(int32_t transport) {
  return transport == TABBRIDGE_TRANSPORT_USB ||
         transport == TABBRIDGE_TRANSPORT_WIFI ||
         transport == TABBRIDGE_TRANSPORT_BOTH;
}

// D-12, provisional: the USB attempt ends on what adb says about the link.
void SettleUsbAttempt(Device* d, bool authorised_live) {
  if (d->transport == TABBRIDGE_TRANSPORT_USB && !authorised_live) {
    // The cable is still present, but adb lost the session. End it first:
    // D-12 only allows transport_failed to change a pending attempt.
    Apply(d, TABBRIDGE_EVENT_USB_DETACHED);
    Apply(d, TABBRIDGE_EVENT_USB_ATTACHED);
  } else if (d->transport == TABBRIDGE_TRANSPORT_FAILED && authorised_live) {
    // The link recovered or the user accepted the key without replugging.
    Apply(d, TABBRIDGE_EVENT_USB_ATTACHED);
  }
  if (d->transport == TABBRIDGE_TRANSPORT_CONNECTING) {
    Apply(d, authorised_live ? TABBRIDGE_EVENT_USB_CONNECTED
                             : TABBRIDGE_EVENT_TRANSPORT_FAILED);
  }
}

void AppendField(std::string* json, const char* key, const char* value) {
  *json += ",\"";
  *json += key;
  *json += "\":\"";
  *json += value;
  *json += "\"";
}

}  // namespace

extern "C" char* tabbridge_connection_refresh(void) {
  std::lock_guard<std::mutex> lock(g_mutex);
  tabbridge::ReachabilityChanges changes;
  tabbridge::DeviceStates states;
  if (!tabbridge::PollReachabilityChanges(&changes, &states)) {
    return nullptr;
  }

  for (const auto& change : changes) {
    Apply(&g_devices[change.first],
          EventForReachability(change.first, change.second));
  }

  for (const auto& entry : states) {
    Device& d = g_devices[entry.first];
    const bool authorised_live = entry.second.rfind("device", 0) == 0;

    // Durable (ADR §5): a reading of "unknown" never erases what is known.
    const int32_t authorisation =
        tabbridge::AuthorisationFor(entry.first, entry.second);
    if (authorisation != TABBRIDGE_AUTH_UNKNOWN) {
      d.authorisation = authorisation;
    }

    if (!tabbridge::IsWirelessSerial(entry.first)) {
      SettleUsbAttempt(&d, authorised_live);
    }

    if (authorised_live && Live(d.transport)) {
      // Cached per build (BE-06): this re-probes nothing on a second pass.
      const int32_t packed = tabbridge_read_capabilities(entry.first.c_str());
      if (packed != TABBRIDGE_CACHE_FAILED) {
        d.uhid = packed & 0xF;
        d.aoa = (packed >> 4) & 0xF;
      }
    }
  }

  std::string json = "[";
  for (const auto& entry : g_devices) {
    const Device& d = entry.second;
    if (json.size() > 1) {
      json += ",";
    }
    json += "{\"serial\":\"" + tabbridge::EscapeJson(entry.first) + "\"";
    AppendField(&json, "authorisation", kAuthorisation[d.authorisation]);
    AppendField(&json, "reachability", kReachability[d.reachability]);
    AppendField(&json, "transport", kTransport[d.transport]);
    AppendField(&json, "uhid", kUhid[d.uhid]);
    AppendField(&json, "aoa", kAoa[d.aoa]);
    AppendField(&json, "renderer", kRenderer[d.renderer]);
    AppendField(&json, "recovery", kRecovery[d.recovery]);
    json += "}";
  }
  json += "]";
  return tabbridge::DuplicateUtf8(json);
}
