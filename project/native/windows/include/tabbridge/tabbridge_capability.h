// BE-07 — the D-05 Mode 2 path choice (R-03).
//
// The rule is normative in ADR.md, "D-05 — the probe rule":
//
//   uhid == AVAILABLE                                  -> Mode 2 via UHID
//   uhid != AVAILABLE and aoa == AVAILABLE and USB     -> Mode 2 via AOA
//   otherwise                                          -> unavailable, with a
//                                                         stated reason
//
// The integer values below mirror the Dart enum declaration order in
// project/flutter/lib/domain/connection/. capability_bridge_test.dart pins
// each one against its Dart index, so the two cannot drift apart.

#ifndef TABBRIDGE_CAPABILITY_H_
#define TABBRIDGE_CAPABILITY_H_

#include <stdint.h>

#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
extern "C" {
#endif

// UhidCapability
#define TABBRIDGE_UHID_UNKNOWN 0
#define TABBRIDGE_UHID_AVAILABLE 1
#define TABBRIDGE_UHID_DENIED_POLICY 2

// AoaCapability
#define TABBRIDGE_AOA_UNKNOWN 0
#define TABBRIDGE_AOA_AVAILABLE 1
#define TABBRIDGE_AOA_NO_HOST_DRIVER 2
#define TABBRIDGE_AOA_UNSUPPORTED 3

// TransportSession
#define TABBRIDGE_TRANSPORT_NONE 0
#define TABBRIDGE_TRANSPORT_CONNECTING 1
#define TABBRIDGE_TRANSPORT_USB 2
#define TABBRIDGE_TRANSPORT_WIFI 3
#define TABBRIDGE_TRANSPORT_BOTH 4
#define TABBRIDGE_TRANSPORT_FAILED 5

// UnavailabilityReason
#define TABBRIDGE_REASON_UHID_DENIED_BY_POLICY 0
#define TABBRIDGE_REASON_NO_HOST_USB_DRIVER 1
#define TABBRIDGE_REASON_NOT_CONNECTED 2
#define TABBRIDGE_REASON_NO_RENDERER 3
#define TABBRIDGE_REASON_NO_DISPLAY_DRIVER 4
#define TABBRIDGE_REASON_AOA_UNSUPPORTED 5
#define TABBRIDGE_REASON_USB_REQUIRED 6
#define TABBRIDGE_REASON_CAPABILITIES_UNKNOWN 7

// Mode2Path
#define TABBRIDGE_MODE2_PATH_NONE 0
#define TABBRIDGE_MODE2_PATH_UHID 1
#define TABBRIDGE_MODE2_PATH_AOA 2

// No reason applies, because a path was chosen.
#define TABBRIDGE_REASON_NONE 0xFF

// Returned for an input outside the ranges above.
#define TABBRIDGE_CAPABILITY_INVALID_INPUT (-1)

// Applies the D-05 rule. Returns the path in the low 8 bits and the reason in
// the next 8 (TABBRIDGE_REASON_NONE when a path was chosen), or
// TABBRIDGE_CAPABILITY_INVALID_INPUT.
TABBRIDGE_API int32_t tabbridge_select_mode2_path(int32_t uhid, int32_t aoa,
                                                  int32_t transport);

// RendererCapability
#define TABBRIDGE_RENDERER_NONE 0
#define TABBRIDGE_RENDERER_APK 1

// DisplayDriverCapability
#define TABBRIDGE_DISPLAY_DRIVER_ABSENT 0
#define TABBRIDGE_DISPLAY_DRIVER_INSTALLED 1

// BE-08 — derived mode availability (R-05, R-06).
//
// ADR.md §5, verbatim:
//
//   mode2_available = (uhid == AVAILABLE and transport in {USB, WIFI, BOTH})
//                  or (aoa  == AVAILABLE and transport == USB)
//
//   mode1_available = display_driver == INSTALLED
//                  and renderer == APK
//                  and transport in {USB, WIFI, BOTH}
//
// ADR N3 makes this derived and never stored: it is recomputed on every call
// and nothing here caches a result.
//
// Returns bit 0 = mode 1 available, bit 1 = mode 2 available, and bits 8 and
// up a mask of (1 << TABBRIDGE_REASON_*) for every reason that applies. A
// reason set is returned rather than one value because more than one can hold
// at once and picking between them is the UI's job, not this function's.
//
// Returns TABBRIDGE_CAPABILITY_INVALID_INPUT for an out-of-range input.
TABBRIDGE_API int64_t tabbridge_derive_availability(int32_t uhid, int32_t aoa,
                                                    int32_t renderer,
                                                    int32_t display_driver,
                                                    int32_t transport);

// Authorisation
#define TABBRIDGE_AUTH_UNKNOWN 0
#define TABBRIDGE_AUTH_UNAUTHORISED 1
#define TABBRIDGE_AUTH_USB 2
#define TABBRIDGE_AUTH_WIFI 3
#define TABBRIDGE_AUTH_BOTH 4
#define TABBRIDGE_AUTH_REVOKED 5

// Reachability
#define TABBRIDGE_REACH_UNREACHABLE 0
#define TABBRIDGE_REACH_USB_PRESENT 1
#define TABBRIDGE_REACH_DISCOVERABLE 2
#define TABBRIDGE_REACH_REACHABLE 3

// ConnectionEvent — the event table in research/q14-connection-state-model.md.
#define TABBRIDGE_EVENT_USB_ATTACHED 0
#define TABBRIDGE_EVENT_USB_DETACHED 1
#define TABBRIDGE_EVENT_WIFI_CONNECTED 2
#define TABBRIDGE_EVENT_WIFI_LOST 3
#define TABBRIDGE_EVENT_IP_CHANGED 4
#define TABBRIDGE_EVENT_MDNS_SEEN 5
#define TABBRIDGE_EVENT_ANDROID_REBOOTED_USB 6
#define TABBRIDGE_EVENT_ANDROID_REBOOTED_WIFI 7
#define TABBRIDGE_EVENT_WIRELESS_DEBUGGING_DISABLED 8
#define TABBRIDGE_EVENT_WINDOWS_REBOOTED 9
#define TABBRIDGE_EVENT_AUTH_REVOKED 10
#define TABBRIDGE_EVENT_PROBE_UHID_FAILED 11
#define TABBRIDGE_EVENT_PROBE_AOA_NO_DRIVER 12
#define TABBRIDGE_EVENT_MODE_START 13
#define TABBRIDGE_EVENT_MODE_STOP 14
// ADR D-12: the transport attempt's outcome, which q14's table omits.
#define TABBRIDGE_EVENT_USB_CONNECTED 15
#define TABBRIDGE_EVENT_TRANSPORT_FAILED 16
#define TABBRIDGE_EVENT_MAX 16

// Recovery — ADR N5 requires every transition to carry one of these.
#define TABBRIDGE_RECOVERY_AUTO 0
#define TABBRIDGE_RECOVERY_NEEDS_USER 1

// BE-09 — applies one event to the connection state (R-07, ADR N1/N5).
//
// Axes go in as their enum indices and come back packed, 4 bits each:
//   0-3 authorisation   4-7 reachability   8-11 transport
//   12-15 uhid          16-19 aoa          20-23 renderer
//   24-27 display_driver                   28-31 recovery
//
// input_capture is not passed: it is a property of the Windows install, and
// no device event can change it.
//
// ADR N1 keeps authorisation and reachability separate, which is what makes
// AUTH_* with UNREACHABLE — authorised but unreachable — expressible at all.
//
// Returns TABBRIDGE_CAPABILITY_INVALID_INPUT for an out-of-range input.
TABBRIDGE_API int64_t tabbridge_apply_connection_event(
    int32_t authorisation, int32_t reachability, int32_t transport,
    int32_t uhid, int32_t aoa, int32_t renderer, int32_t display_driver,
    int32_t event);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_CAPABILITY_H_
