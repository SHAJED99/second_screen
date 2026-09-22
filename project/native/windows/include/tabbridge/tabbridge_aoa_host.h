// BE-05, host half — is there a Windows driver for the AOA accessory interface?
//
// Kept apart from the device half on purpose: whether the phone speaks AOA and
// whether Windows can drive its accessory interface are different facts with
// different remedies (q14: probe_aoa_no_driver is a host-side remedy).
//
// "Host driver" is Q-13's definition: WinUSB bound to the accessory-mode
// interface (USB\VID_18D1, accessory PIDs, interface 0). It is present when
// either
//   - a published driver package (oem*.inf) maps an accessory hardware ID to
//     WinUSB, or
//   - an accessory interface this host has already seen is bound to WinUSB.
// Absent only when both scans completed and found neither. Anything short of
// that is unknown, never absent.
//
// Nothing here touches USB: no device is opened, so adb keeps its interface.

#ifndef TABBRIDGE_AOA_HOST_H_
#define TABBRIDGE_AOA_HOST_H_

#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
namespace tabbridge {

enum class AoaHostDriver { kAbsent, kPresent, kUnknown };

AoaHostDriver ProbeAoaHostDriver();

}  // namespace tabbridge

extern "C" {
#endif

// Points the driver-store scan at another directory of .inf files. Exists so
// tests can plant a package without writing to %windir%\INF. NULL restores
// the default. The path is copied.
TABBRIDGE_API void tabbridge_set_inf_directory(const char* path);

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_AOA_HOST_H_
