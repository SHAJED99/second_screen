#include "tabbridge/tabbridge_probe.h"

#include <string>

#include "tabbridge/tabbridge_adb_internal.h"
#include "tabbridge/tabbridge_aoa_host.h"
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

// Android's documented declaration that the device can act as a USB accessory
// — PackageManager.FEATURE_USB_ACCESSORY. Read through the shell like any
// other query, so adb keeps the USB interface.
constexpr char kAccessoryFeature[] = "feature:android.hardware.usb.accessory";

enum class DeviceAccessory { kSupported, kUnsupported, kUnknown };

DeviceAccessory ProbeDeviceAccessory(const std::string& serial,
                                     bool* adb_ran) {
  std::string output;
  *adb_ran = tabbridge::RunAdb(
      tabbridge::SerialArgument(serial) + " shell pm list features", &output);
  if (!*adb_ran) {
    return DeviceAccessory::kUnknown;
  }
  if (output.find(kAccessoryFeature) != std::string::npos) {
    return DeviceAccessory::kSupported;
  }
  // A feature list without it is the device saying no. No feature list at
  // all is adb failing to ask — not attached, unauthorised — so no verdict.
  return output.find("feature:") != std::string::npos
             ? DeviceAccessory::kUnsupported
             : DeviceAccessory::kUnknown;
}

}  // namespace

extern "C" int32_t tabbridge_probe_aoa(const char* serial) {
  if (serial == nullptr || serial[0] == 0) {
    return TABBRIDGE_PROBE_FAILED;
  }
  // AOA is USB-only. Over Wi-Fi the probe waits for a USB serial rather than
  // answering for a transport AOA cannot use.
  if (tabbridge::IsWirelessSerial(serial)) {
    return TABBRIDGE_AOA_UNKNOWN;
  }

  bool adb_ran = false;
  switch (ProbeDeviceAccessory(serial, &adb_ran)) {
    case DeviceAccessory::kUnsupported:
      return TABBRIDGE_AOA_UNSUPPORTED;
    case DeviceAccessory::kUnknown:
      return adb_ran ? TABBRIDGE_AOA_UNKNOWN : TABBRIDGE_PROBE_FAILED;
    case DeviceAccessory::kSupported:
      break;
  }

  // AVAILABLE is deliberately unreachable: a present WinUSB binding is not
  // TabBridge's signed driver (R-18), and claiming the path works before that
  // driver exists would be false. Present stays UNKNOWN until it does.
  return tabbridge::ProbeAoaHostDriver() == tabbridge::AoaHostDriver::kAbsent
             ? TABBRIDGE_AOA_NO_HOST_DRIVER
             : TABBRIDGE_AOA_UNKNOWN;
}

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
