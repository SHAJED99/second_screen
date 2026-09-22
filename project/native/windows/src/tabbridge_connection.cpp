// BE-09 — the connection state machine (R-07, ADR N1/N5).
//
// Transitions come from the event table in
// project/docs/research/q14-connection-state-model.md. Nothing is invented
// here: each case below is one row of that table, or one of the two rows ADR
// D-12 added.

#include "tabbridge/tabbridge_capability.h"

namespace {

struct State {
  int32_t authorisation;
  int32_t reachability;
  int32_t transport;
  int32_t uhid;
  int32_t aoa;
  int32_t renderer;
  int32_t display_driver;
};

bool HasUsb(int32_t transport) {
  return transport == TABBRIDGE_TRANSPORT_USB ||
         transport == TABBRIDGE_TRANSPORT_BOTH;
}

bool HasWifi(int32_t transport) {
  return transport == TABBRIDGE_TRANSPORT_WIFI ||
         transport == TABBRIDGE_TRANSPORT_BOTH;
}

int32_t TransportFrom(bool usb, bool wifi) {
  if (usb && wifi) return TABBRIDGE_TRANSPORT_BOTH;
  if (usb) return TABBRIDGE_TRANSPORT_USB;
  if (wifi) return TABBRIDGE_TRANSPORT_WIFI;
  return TABBRIDGE_TRANSPORT_NONE;
}

// Reachability follows from what is still carrying traffic. A device with no
// transport is UNREACHABLE — and ADR N1 leaves authorisation untouched, which
// is precisely the "authorised but unreachable" state (R-07).
int32_t ReachabilityFor(int32_t transport) {
  if (HasUsb(transport)) return TABBRIDGE_REACH_USB_PRESENT;
  if (HasWifi(transport)) return TABBRIDGE_REACH_REACHABLE;
  return TABBRIDGE_REACH_UNREACHABLE;
}

void DropUsb(State* s) {
  s->transport = TransportFrom(false, HasWifi(s->transport));
  s->reachability = ReachabilityFor(s->transport);
  // The accessory session dies with the cable.
  if (s->aoa == TABBRIDGE_AOA_AVAILABLE) {
    s->aoa = TABBRIDGE_AOA_UNKNOWN;
  }
}

void DropWifi(State* s) {
  s->transport = TransportFrom(HasUsb(s->transport), false);
  s->reachability = ReachabilityFor(s->transport);
}

bool InRange(int32_t v, int32_t high) { return v >= 0 && v <= high; }

}  // namespace

extern "C" int64_t tabbridge_apply_connection_event(
    int32_t authorisation, int32_t reachability, int32_t transport,
    int32_t uhid, int32_t aoa, int32_t renderer, int32_t display_driver,
    int32_t event) {
  if (!InRange(authorisation, TABBRIDGE_AUTH_REVOKED) ||
      !InRange(reachability, TABBRIDGE_REACH_REACHABLE) ||
      !InRange(transport, TABBRIDGE_TRANSPORT_FAILED) ||
      !InRange(uhid, TABBRIDGE_UHID_DENIED_POLICY) ||
      !InRange(aoa, TABBRIDGE_AOA_UNSUPPORTED) ||
      !InRange(renderer, TABBRIDGE_RENDERER_APK) ||
      !InRange(display_driver, TABBRIDGE_DISPLAY_DRIVER_INSTALLED) ||
      !InRange(event, TABBRIDGE_EVENT_MAX)) {
    return TABBRIDGE_CAPABILITY_INVALID_INPUT;
  }

  State s{authorisation, reachability, transport,
          uhid,          aoa,          renderer,
          display_driver};
  int32_t recovery = TABBRIDGE_RECOVERY_AUTO;

  switch (event) {
    case TABBRIDGE_EVENT_USB_ATTACHED:
      s.reachability = TABBRIDGE_REACH_USB_PRESENT;
      s.transport = TABBRIDGE_TRANSPORT_CONNECTING;
      break;

    case TABBRIDGE_EVENT_USB_DETACHED:
      DropUsb(&s);
      break;

    case TABBRIDGE_EVENT_WIFI_CONNECTED:
      s.transport = TransportFrom(HasUsb(s.transport), true);
      s.reachability = ReachabilityFor(s.transport);
      break;

    case TABBRIDGE_EVENT_WIFI_LOST:
      DropWifi(&s);
      break;

    case TABBRIDGE_EVENT_IP_CHANGED:
    case TABBRIDGE_EVENT_MDNS_SEEN:
      s.reachability = TABBRIDGE_REACH_DISCOVERABLE;
      break;

    case TABBRIDGE_EVENT_ANDROID_REBOOTED_USB:
      // The cable survives the reboot, so this recovers by itself.
      s.renderer = TABBRIDGE_RENDERER_NONE;
      break;

    case TABBRIDGE_EVENT_ANDROID_REBOOTED_WIFI:
    case TABBRIDGE_EVENT_WIRELESS_DEBUGGING_DISABLED:
      // Q-11 L9 / ADR C6: wireless debugging is a per-boot toggle, so trust is
      // intact but the device is not listening. Authorisation is deliberately
      // left alone — collapsing it here would destroy the R-07 state.
      s.renderer = TABBRIDGE_RENDERER_NONE;
      DropWifi(&s);
      recovery = TABBRIDGE_RECOVERY_NEEDS_USER;
      break;

    case TABBRIDGE_EVENT_WINDOWS_REBOOTED:
      s.transport = TABBRIDGE_TRANSPORT_NONE;
      s.reachability = TABBRIDGE_REACH_UNREACHABLE;
      s.renderer = TABBRIDGE_RENDERER_NONE;
      break;

    case TABBRIDGE_EVENT_AUTH_REVOKED:
      s.authorisation = TABBRIDGE_AUTH_REVOKED;
      s.transport = TABBRIDGE_TRANSPORT_NONE;
      s.reachability = TABBRIDGE_REACH_UNREACHABLE;
      recovery = TABBRIDGE_RECOVERY_NEEDS_USER;
      break;

    case TABBRIDGE_EVENT_PROBE_UHID_FAILED:
      // ADR N2: sticky until the OS build changes. Not a user problem — the
      // AOA path is tried next.
      s.uhid = TABBRIDGE_UHID_DENIED_POLICY;
      break;

    case TABBRIDGE_EVENT_PROBE_AOA_NO_DRIVER:
      // Host-side remedy, so the user has something to do.
      s.aoa = TABBRIDGE_AOA_NO_HOST_DRIVER;
      recovery = TABBRIDGE_RECOVERY_NEEDS_USER;
      break;

    case TABBRIDGE_EVENT_USB_CONNECTED:
      // ADR D-12: q14's "Connecting --> Connected: channel up", for USB.
      s.transport = TransportFrom(true, HasWifi(s.transport));
      s.reachability = ReachabilityFor(s.transport);
      break;
    case TABBRIDGE_EVENT_TRANSPORT_FAILED:
      // ADR D-12: q14's "Connecting --> Failed". Only an attempt can fail; a
      // channel that is already up is lost through usb_detached / wifi_lost.
      // The user has to act — authorise the device, or replug it.
      if (s.transport == TABBRIDGE_TRANSPORT_CONNECTING) {
        s.transport = TABBRIDGE_TRANSPORT_FAILED;
      }
      recovery = TABBRIDGE_RECOVERY_NEEDS_USER;
      break;
    case TABBRIDGE_EVENT_MODE_START:
    case TABBRIDGE_EVENT_MODE_STOP:
      // Session only; no axis moves.
      break;

    default:
      return TABBRIDGE_CAPABILITY_INVALID_INPUT;
  }

  return (static_cast<int64_t>(s.authorisation)) |
         (static_cast<int64_t>(s.reachability) << 4) |
         (static_cast<int64_t>(s.transport) << 8) |
         (static_cast<int64_t>(s.uhid) << 12) |
         (static_cast<int64_t>(s.aoa) << 16) |
         (static_cast<int64_t>(s.renderer) << 20) |
         (static_cast<int64_t>(s.display_driver) << 24) |
         (static_cast<int64_t>(recovery) << 28);
}
