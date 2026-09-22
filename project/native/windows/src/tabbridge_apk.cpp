#include "tabbridge/tabbridge_apk.h"

#include <cstdlib>
#include <string>

#include "tabbridge/tabbridge_adb_internal.h"
#include "tabbridge/tabbridge_json_internal.h"

namespace {

// An install streams the whole APK, over Wi-Fi as well as USB, so it gets far
// longer than a query. Still bounded: a wedged install must not hang the app.
constexpr unsigned long kInstallTimeoutMs = 5 * 60 * 1000;

bool Missing(const char* value) { return value == nullptr || value[0] == 0; }

// Package names reach the device's shell, so only the characters a package
// name can contain are let through.
bool IsPackageName(const std::string& value) {
  for (const char c : value) {
    const bool ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                    (c >= '0' && c <= '9') || c == '.' || c == '_';
    if (!ok) {
      return false;
    }
  }
  return !value.empty();
}

bool HasLine(const std::string& output, const std::string& line) {
  size_t at = output.find(line);
  while (at != std::string::npos) {
    const bool starts = at == 0 || output[at - 1] == '\n';
    const size_t end = at + line.size();
    const bool ends = end == output.size() || output[end] == '\r' ||
                      output[end] == '\n';
    if (starts && ends) {
      return true;
    }
    at = output.find(line, at + 1);
  }
  return false;
}

// "Failure [INSTALL_FAILED_X: detail]" -> "INSTALL_FAILED_X". Without a
// bracketed code, the last non-empty line, verbatim.
std::string FailureReason(const std::string& output) {
  const size_t open = output.find("Failure [");
  if (open != std::string::npos) {
    const size_t start = open + 9;
    const size_t end = output.find_first_of("]: ", start);
    return output.substr(start, end == std::string::npos ? std::string::npos
                                                         : end - start);
  }
  size_t end = output.find_last_not_of("\r\n");
  if (end == std::string::npos) {
    return "no output";
  }
  const size_t start = output.rfind('\n', end);
  return output.substr(start == std::string::npos ? 0 : start + 1,
                       end - (start == std::string::npos ? 0 : start + 1) + 1);
}

// The text after `key` up to the end of its line, or empty. A versionName
// can contain spaces, so only the line ends it.
std::string FieldAfter(const std::string& output, const std::string& key) {
  const size_t at = output.find(key);
  if (at == std::string::npos) {
    return std::string();
  }
  const size_t start = at + key.size();
  const size_t end = output.find_first_of("\r\n", start);
  return output.substr(start, end == std::string::npos ? std::string::npos
                                                       : end - start);
}

}  // namespace

extern "C" char* tabbridge_apk_install(const char* serial,
                                       const char* apk_path) {
  if (Missing(serial) || Missing(apk_path)) {
    return nullptr;
  }

  std::string output;
  if (!tabbridge::RunAdb(tabbridge::SerialArgument(serial) + " install -r \"" +
                             apk_path + "\"",
                         &output, kInstallTimeoutMs)) {
    return nullptr;
  }

  if (HasLine(output, "Success")) {
    return tabbridge::DuplicateUtf8("{\"installed\":true}");
  }
  return tabbridge::DuplicateUtf8("{\"installed\":false,\"reason\":\"" +
                                  tabbridge::EscapeJson(FailureReason(output)) +
                                  "\"}");
}

extern "C" char* tabbridge_apk_installed_version(const char* serial,
                                                 const char* package) {
  if (Missing(serial) || Missing(package) || !IsPackageName(package)) {
    return nullptr;
  }
  const std::string target = tabbridge::SerialArgument(serial);

  std::string paths;
  if (!tabbridge::RunAdb(target + " shell pm path " + package, &paths)) {
    return nullptr;
  }
  if (paths.rfind("error:", 0) == 0) {
    return nullptr;  // adb could not reach the device: no answer at all
  }
  if (paths.find("package:") == std::string::npos) {
    return tabbridge::DuplicateUtf8("{\"installed\":false}");
  }

  std::string dump;
  if (!tabbridge::RunAdb(target + " shell dumpsys package " + package,
                         &dump)) {
    return nullptr;
  }
  // "versionCode=1 minSdk=24 targetSdk=36": the number ends at the space.
  const long long code =
      std::strtoll(FieldAfter(dump, "versionCode=").c_str(), nullptr, 10);
  return tabbridge::DuplicateUtf8(
      "{\"installed\":true,\"versionName\":\"" +
      tabbridge::EscapeJson(FieldAfter(dump, "versionName=")) +
      "\",\"versionCode\":" + std::to_string(code) + "}");
}

extern "C" int32_t tabbridge_apk_remove(const char* serial,
                                        const char* package) {
  if (Missing(serial) || Missing(package) || !IsPackageName(package)) {
    return TABBRIDGE_APK_FAILED;
  }

  std::string output;
  if (!tabbridge::RunAdb(
          tabbridge::SerialArgument(serial) + " uninstall " + package,
          &output)) {
    return TABBRIDGE_APK_FAILED;
  }
  return HasLine(output, "Success") ? 1 : 0;
}
