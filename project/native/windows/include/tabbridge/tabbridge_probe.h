// Capability probes — the runtime half of ADR D-05.
//
// No device list, no version floor (D-02, D-03, D-05): each capability is
// tested on the device itself and the answer is whatever the device says.
// Results are TABBRIDGE_UHID_* / TABBRIDGE_AOA_* indices from
// tabbridge_capability.h, carried on the packed int ABI (D-11).

#ifndef TABBRIDGE_PROBE_H_
#define TABBRIDGE_PROBE_H_

#include "tabbridge/tabbridge_native.h"

// Returned when adb could not be run or the serial was missing. Never a valid
// enum index.
#define TABBRIDGE_PROBE_FAILED (-1)

#ifdef __cplusplus
extern "C" {
#endif

// BE-04 — can the shell user open /dev/uhid on this device (R-01)?
//
// This is Q-08's T1: the open is what an OEM's SELinux policy allows or
// denies, so it is the whole test. Nothing is created — a /dev/uhid
// descriptor does nothing until a UHID_CREATE2 is written to it, and this
// probe writes nothing.
//
//   TABBRIDGE_UHID_AVAILABLE       the open succeeded
//   TABBRIDGE_UHID_DENIED_POLICY   the open failed. q14's probe_uhid_failed:
//                                  cached and sticky until the build changes
//   TABBRIDGE_UHID_UNKNOWN         the probe never ran — serial not attached,
//                                  or the shell did not answer. Not a verdict,
//                                  so never cached
//   TABBRIDGE_PROBE_FAILED         adb could not be run
//
// A denial is an answer, never a failure.
TABBRIDGE_API int32_t tabbridge_probe_uhid(const char* serial);

// BE-05 — AOA on this device and this host (R-02), without taking USB from
// adb. Two separate facts, composed per ADR §5's `aoa` axis:
//
//   device  Android's FEATURE_USB_ACCESSORY, read over adb's shell
//   host    WinUSB for the accessory interface — tabbridge_aoa_host.h
//
//   TABBRIDGE_AOA_UNSUPPORTED     the device declares no accessory support
//   TABBRIDGE_AOA_NO_HOST_DRIVER  the device supports it and the host scan
//                                 established that no driver exists
//   TABBRIDGE_AOA_UNKNOWN         no verdict: a Wi-Fi serial (AOA is USB-only,
//                                 so it waits for a USB probe), the device did
//                                 not answer, or a host driver exists or could
//                                 not be ruled out
//   TABBRIDGE_PROBE_FAILED        adb could not be run
//
// Never TABBRIDGE_AOA_AVAILABLE: that needs TabBridge's signed accessory
// driver (R-18), which does not exist yet. Confirming AOAv2 itself needs
// GET_PROTOCOL on EP0, which adb owns; Q-13 puts AOAv2 on every device since
// Android 4.1, and the start of an AOA session is where it gets confirmed.
//
// Not representable in ADR §5: an accessory session already held by another
// application (CF-5). The device still reports its capability; that session
// is not this probe's to see.
TABBRIDGE_API int32_t tabbridge_probe_aoa(const char* serial);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_PROBE_H_
