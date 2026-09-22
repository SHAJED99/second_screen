// INT-01 — the connection manager: ADR §5's five axes, per device, live.
//
// ADR §4 puts the connection/capability layer native, exposed to Flutter. This
// is where the pieces meet: the reachability watcher (BE-10) and adb's device
// states become connection events, the state machine (BE-09, D-12) applies
// them, authorisation is read (BE-02) and capabilities come from the cache
// (BE-06, which runs BE-04/BE-05 once per build).
//
// Event sources, and nothing else:
//
//   reachability usbPresent             usb_attached      (q14)
//   reachability discoverable           mdns_seen         (q14)
//   reachability reachable              wifi_connected    (q14)
//   reachability unreachable, USB       usb_detached      (q14)
//   reachability unreachable, Wi-Fi     wifi_lost         (q14)
//   USB attempt, adb state "device"     usb_connected     (D-12, provisional)
//   USB attempt, any other adb state    transport_failed  (D-12)
//
// D-12 is provisional: an authorised live adb USB link stands in for the USB
// session until Q-03 is measured.
//
// A device that leaves is kept, not forgotten: its authorisation is durable,
// and "authorised but unreachable" (R-07) is exactly that retained state.

#ifndef TABBRIDGE_CONNECTION_MANAGER_H_
#define TABBRIDGE_CONNECTION_MANAGER_H_

#include "tabbridge/tabbridge_json.h"
#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
extern "C" {
#endif

// Brings every known device up to date and returns them all, as a JSON array
// with SH-01's axis names and Dart enum names as values:
//
//   [{"serial":"...","authorisation":"authUsb","reachability":"usbPresent",
//     "transport":"usb","uhid":"available","aoa":"noHostDriver",
//     "renderer":"none","recovery":"auto"}]
//
// `recovery` is the tag (ADR N5) of the last transition that device took.
// Mode availability is not included: it is derived on demand (N3) through
// tabbridge_derive_availability.
//
// This is the reachability watcher's consumer; the app calls this instead of
// tabbridge_reachability_poll. NULL only when adb could not be run, in which
// case no state changes. Caller frees with tabbridge_free_string.
TABBRIDGE_API char* tabbridge_connection_refresh(void);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_CONNECTION_MANAGER_H_
