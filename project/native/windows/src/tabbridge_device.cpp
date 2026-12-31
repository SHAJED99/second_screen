#include "tabbridge/tabbridge_device.h"

#include <windows.h>

#include <string>
#include <utility>
#include <vector>

#include "tabbridge/tabbridge_adb_internal.h"
#include "tabbridge/tabbridge_capability.h"
#include "tabbridge/tabbridge_json_internal.h"

namespace {

// How often a running child is checked for output, exit and the deadline.
constexpr DWORD kPollMs = 20;

// Large enough that adb's biggest answer here (getprop, ~30 KB) never blocks
// the child on a full pipe between drains.
constexpr DWORD kPipeBytes = 1 << 20;

// Reads whatever the pipe holds right now, without blocking.
void DrainPipe(HANDLE pipe, std::string* out) {
  char buffer[4096];
  DWORD available = 0;
  while (PeekNamedPipe(pipe, nullptr, 0, nullptr, &available, nullptr) &&
         available > 0) {
    DWORD read = 0;
    const DWORD want =
        available < sizeof(buffer) ? available : sizeof(buffer);
    if (!ReadFile(pipe, buffer, want, &read, nullptr) || read == 0) {
      return;
    }
    out->append(buffer, read);
  }
}

// Set by tabbridge_set_adb_path; empty means "use the default".
std::string g_adb_path;

std::string ExecutableDirectory() {
  wchar_t buffer[MAX_PATH] = {0};
  const DWORD length = GetModuleFileNameW(nullptr, buffer, MAX_PATH);
  if (length == 0 || length == MAX_PATH) {
    return std::string();
  }

  std::wstring path(buffer, length);
  const size_t slash = path.find_last_of(L'\\');
  if (slash == std::wstring::npos) {
    return std::string();
  }
  path.resize(slash);

  const int size = WideCharToMultiByte(CP_UTF8, 0, path.c_str(),
                                       static_cast<int>(path.size()), nullptr,
                                       0, nullptr, nullptr);
  std::string utf8(static_cast<size_t>(size), '\0');
  WideCharToMultiByte(CP_UTF8, 0, path.c_str(), static_cast<int>(path.size()),
                      &utf8[0], size, nullptr, nullptr);
  return utf8;
}

std::string ResolveAdbPath() {
  if (!g_adb_path.empty()) {
    return g_adb_path;
  }
  // ADB-BIN: bundled beside the app, never from PATH.
  const std::string dir = ExecutableDirectory();
  return dir.empty() ? std::string("adb.exe") : dir + "\\adb\\adb.exe";
}

std::wstring ToWide(const std::string& value) {
  if (value.empty()) {
    return std::wstring();
  }
  const int size = MultiByteToWideChar(CP_UTF8, 0, value.c_str(),
                                       static_cast<int>(value.size()), nullptr,
                                       0);
  std::wstring wide(static_cast<size_t>(size), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, value.c_str(),
                      static_cast<int>(value.size()), &wide[0], size);
  return wide;
}

std::string Trim(const std::string& value) {
  const size_t first = value.find_first_not_of(" \t\r\n");
  if (first == std::string::npos) {
    return std::string();
  }
  const size_t last = value.find_last_not_of(" \t\r\n");
  return value.substr(first, last - first + 1);
}

// Serials of devices in the "device" state.
//
// Deliberately excludes "unauthorized", "offline" and "no permissions": those
// are authorisation and reachability, which BE-02 and BE-10 own. Listing them
// here would collapse axes ADR N1 keeps apart.
std::vector<std::string> ParseDeviceSerials(const std::string& output) {
  std::vector<std::string> serials;
  for (const auto& entry : tabbridge::ParseDeviceStates(output)) {
    if (entry.second.rfind("device", 0) == 0) {
      serials.push_back(entry.first);
    }
  }
  return serials;
}

// Pulls one property out of `getprop` output, which is one
// "[key]: [value]" per line.
std::string PropertyValue(const std::string& properties,
                          const std::string& key) {
  const std::string needle = "[" + key + "]: [";
  const size_t at = properties.find(needle);
  if (at == std::string::npos) {
    return std::string();
  }
  const size_t value_start = at + needle.size();
  const size_t value_end = properties.find(']', value_start);
  if (value_end == std::string::npos) {
    return std::string();
  }
  // Verbatim, per SH-03: no trimming, no case folding. Two devices can
  // legitimately differ only by whitespace.
  return properties.substr(value_start, value_end - value_start);
}

// The integer after `label` on its own line of `wm` output, or -1.
//
// `wm` prints a "Physical" line and, when the user or OEM has changed it, an
// "Override" line as well. Only the physical value is the device's real
// geometry (R-15), so the label is matched in full.
long long WmValue(const std::string& output, const std::string& label) {
  const size_t at = output.find(label);
  if (at == std::string::npos) {
    return -1;
  }
  size_t cursor = at + label.size();
  long long value = 0;
  bool any = false;
  while (cursor < output.size() && output[cursor] >= '0' &&
         output[cursor] <= '9') {
    value = value * 10 + (output[cursor] - '0');
    any = true;
    ++cursor;
    if (value > 1000000) {
      return -1;
    }
  }
  return any ? value : -1;
}

void AppendString(std::string* json, const char* key,
                  const std::string& value) {
  *json += "\"";
  *json += key;
  *json += "\":\"";
  *json += tabbridge::EscapeJson(value);
  *json += "\"";
}

}  // namespace

namespace tabbridge {

// Runs adb with `arguments` and captures stdout. Returns false if the process
// could not be started at all, which is the only case the caller reports as a
// failure — a non-zero exit with output is adb telling us something.
bool RunAdb(const std::string& arguments, std::string* out,
            unsigned long timeout_ms) {
  out->clear();

  SECURITY_ATTRIBUTES security{};
  security.nLength = sizeof(security);
  security.bInheritHandle = TRUE;

  HANDLE read_end = nullptr;
  HANDLE write_end = nullptr;
  if (!CreatePipe(&read_end, &write_end, &security, kPipeBytes)) {
    return false;
  }
  // The child must not inherit our read end, or the pipe never reports EOF.
  SetHandleInformation(read_end, HANDLE_FLAG_INHERIT, 0);

  STARTUPINFOW startup{};
  startup.cb = sizeof(startup);
  startup.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
  startup.hStdOutput = write_end;
  startup.hStdError = write_end;
  startup.hStdInput = nullptr;
  // adb is a console program; without this every call flashes a window.
  startup.wShowWindow = SW_HIDE;

  std::wstring command =
      L"\"" + ToWide(ResolveAdbPath()) + L"\" " + ToWide(arguments);
  // CreateProcessW may write to the command line buffer.
  std::vector<wchar_t> mutable_command(command.begin(), command.end());
  mutable_command.push_back(L'\0');

  PROCESS_INFORMATION process{};
  const BOOL started =
      CreateProcessW(nullptr, mutable_command.data(), nullptr, nullptr, TRUE,
                     CREATE_NO_WINDOW, nullptr, nullptr, &startup, &process);

  CloseHandle(write_end);
  if (!started) {
    CloseHandle(read_end);
    return false;
  }

  // Never wait forever: a wedged child must not take the UI with it. The
  // bound is on the process, not on the pipe — reading to EOF first would
  // wait out any child that holds the pipe open, so the deadline has to be
  // checked while reading, and output is drained rather than read blocking.
  const ULONGLONG deadline = GetTickCount64() + timeout_ms;
  bool exited = false;
  for (;;) {
    DrainPipe(read_end, out);
    if (exited) {
      break;
    }
    if (WaitForSingleObject(process.hProcess, kPollMs) == WAIT_OBJECT_0) {
      exited = true;  // one more drain picks up the last output
    } else if (GetTickCount64() >= deadline) {
      TerminateProcess(process.hProcess, 1);
      WaitForSingleObject(process.hProcess, kPollMs);
      exited = true;
    }
  }

  CloseHandle(read_end);
  CloseHandle(process.hProcess);
  CloseHandle(process.hThread);
  return true;
}

// Quoted so a serial is always one argument to adb.
std::string SerialArgument(const std::string& serial) {
  return "-s \"" + serial + "\"";
}

// One "serial<whitespace>state" entry per line of `adb devices`, in order.
std::vector<std::pair<std::string, std::string>> ParseDeviceStates(
    const std::string& output) {
  std::vector<std::pair<std::string, std::string>> entries;
  size_t start = 0;

  while (start <= output.size()) {
    const size_t end = output.find('\n', start);
    const std::string line =
        Trim(output.substr(start, end == std::string::npos ? std::string::npos
                                                           : end - start));
    start = (end == std::string::npos) ? output.size() + 1 : end + 1;

    if (line.empty() || line.rfind("List of devices", 0) == 0 ||
        line.rfind("*", 0) == 0) {
      continue;
    }

    const size_t tab = line.find_first_of(" \t");
    if (tab == std::string::npos) {
      continue;
    }
    const std::string serial = line.substr(0, tab);
    if (!serial.empty()) {
      entries.emplace_back(serial, Trim(line.substr(tab)));
    }
  }
  return entries;
}

// A wireless-debugging serial is either an mDNS service name or host:port.
// Everything else adb lists came over USB.
bool IsWirelessSerial(const std::string& serial) {
  return serial.find("._adb-tls-connect._tcp") != std::string::npos ||
         serial.find(':') != std::string::npos;
}

int32_t AuthorisationFor(const std::string& serial, const std::string& state) {
  if (state.rfind("device", 0) == 0) {
    // One serial is one transport. AUTH_BOTH and REVOKED need history
    // across serials and time, which the state machine (BE-09) holds.
    return IsWirelessSerial(serial) ? TABBRIDGE_AUTH_WIFI : TABBRIDGE_AUTH_USB;
  }
  if (state.rfind("unauthorized", 0) == 0) {
    return TABBRIDGE_AUTH_UNAUTHORISED;
  }
  // offline, authorizing, recovery, ...: adb cannot say whether the key was
  // accepted, so neither can we.
  return TABBRIDGE_AUTH_UNKNOWN;
}

}  // namespace tabbridge

extern "C" void tabbridge_set_adb_path(const char* path) {
  g_adb_path = (path == nullptr) ? std::string() : std::string(path);
}

extern "C" char* tabbridge_get_adb_path(void) {
  return tabbridge::DuplicateUtf8(ResolveAdbPath());
}

extern "C" char* tabbridge_list_devices(void) {
  std::string listing;
  if (!tabbridge::RunAdb("devices", &listing)) {
    // adb itself could not be started. Distinct from "no devices".
    return nullptr;
  }

  const std::vector<std::string> serials = ParseDeviceSerials(listing);

  std::string json = "[";
  for (size_t i = 0; i < serials.size(); ++i) {
    const std::string& serial = serials[i];

    std::string properties;
    if (!tabbridge::RunAdb("-s " + serial + " shell getprop", &properties)) {
      continue;
    }

    const std::string sdk = PropertyValue(properties, "ro.build.version.sdk");

    if (i != 0 && json.size() > 1) {
      json += ",";
    }
    json += "{";
    AppendString(&json, "serial", serial);
    json += ",";
    AppendString(&json, "manufacturer",
                 PropertyValue(properties, "ro.product.manufacturer"));
    json += ",";
    AppendString(&json, "model", PropertyValue(properties, "ro.product.model"));
    json += ",";
    AppendString(&json, "release",
                 PropertyValue(properties, "ro.build.version.release"));
    json += ",";
    // sdk is a number in the schema. An unreadable value becomes 0 rather than
    // a guess; D-03 forbids a version floor, so nothing compares it anyway.
    json += "\"sdk\":";
    json += sdk.empty() ? "0" : std::to_string(std::atoi(sdk.c_str()));
    json += ",";
    AppendString(&json, "buildId", PropertyValue(properties, "ro.build.id"));
    json += ",";
    AppendString(&json, "abi", PropertyValue(properties, "ro.product.cpu.abi"));
    json += "}";
  }
  json += "]";

  return tabbridge::DuplicateUtf8(json);
}

extern "C" int32_t tabbridge_read_authorisation(const char* serial) {
  if (serial == nullptr || *serial == '\0') {
    return TABBRIDGE_DEVICE_FAILED;
  }

  std::string listing;
  if (!tabbridge::RunAdb("devices", &listing)) {
    return TABBRIDGE_DEVICE_FAILED;
  }

  for (const auto& entry : tabbridge::ParseDeviceStates(listing)) {
    if (entry.first == serial) {
      return tabbridge::AuthorisationFor(entry.first, entry.second);
    }
  }
  // Not listed at all: never seen, as far as this host can tell right now.
  return TABBRIDGE_AUTH_UNKNOWN;
}

extern "C" char* tabbridge_read_display_metrics(const char* serial) {
  if (serial == nullptr || serial[0] == 0) {
    return nullptr;
  }

  std::string size;
  std::string density;
  const std::string target = tabbridge::SerialArgument(serial);
  if (!tabbridge::RunAdb(target + " shell wm size", &size) ||
      !tabbridge::RunAdb(target + " shell wm density", &density)) {
    return nullptr;
  }

  // "Physical size: 1080x2400"
  const long long width = WmValue(size, "Physical size: ");
  const size_t cross = size.find('x', size.find("Physical size: "));
  const long long height =
      cross == std::string::npos ? -1 : WmValue(size.substr(cross), "x");
  // "Physical density: 440"
  const long long dpi = WmValue(density, "Physical density: ");

  if (width <= 0 || height <= 0 || dpi <= 0) {
    // Unknown serial, a device that went away, or output we do not
    // recognise. No guess: SH-03 requires positive real values.
    return nullptr;
  }

  const std::string json = "{\"width\":" + std::to_string(width) +
                           ",\"height\":" + std::to_string(height) +
                           ",\"density\":" + std::to_string(dpi) + "}";
  return tabbridge::DuplicateUtf8(json);
}
