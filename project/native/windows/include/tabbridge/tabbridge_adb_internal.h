// The adb process runner, shared by the native layers that talk to a device.
//
// Internal: not exported, never seen by Dart. It exists so the device layer
// (BE-01..BE-03, BE-11), the capability layer (BE-04) and the connection layer
// (BE-10) run adb one way — bundled path, no console window, bounded wait —
// rather than three. ADB-INT: adb stays replaceable behind this one function.

#ifndef TABBRIDGE_ADB_INTERNAL_H_
#define TABBRIDGE_ADB_INTERNAL_H_

#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace tabbridge {

// adb answers a query in well under a second; anything past this is wedged.
constexpr unsigned long kAdbTimeoutMs = 15000;

// Runs the bundled adb with `arguments` and captures stdout and stderr into
// `out`. Returns false only if the process could not be started; a non-zero
// exit with output is adb telling us something.
//
// A child still running at `timeout_ms` is terminated and whatever it printed
// is returned. The bound holds even if the child keeps the pipe open.
bool RunAdb(const std::string& arguments, std::string* out,
            unsigned long timeout_ms = kAdbTimeoutMs);

// "-s <serial>", quoted so a serial is always one argument to adb.
std::string SerialArgument(const std::string& serial);

// One (serial, state) pair per device line of `adb devices`, in order. The
// state is adb's word for it: "device", "unauthorized", "offline", ...
std::vector<std::pair<std::string, std::string>> ParseDeviceStates(
    const std::string& output);

// True for a wireless-debugging serial: an mDNS service name or host:port.
// Everything else adb lists came over USB.
bool IsWirelessSerial(const std::string& serial);

// BE-02's mapping from one `adb devices` state to a TABBRIDGE_AUTH_* index.
int32_t AuthorisationFor(const std::string& serial, const std::string& state);

}  // namespace tabbridge

#endif  // TABBRIDGE_ADB_INTERNAL_H_
