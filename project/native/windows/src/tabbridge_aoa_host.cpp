#include "tabbridge/tabbridge_aoa_host.h"

// clang-format off
#include <windows.h>
#include <setupapi.h>
// clang-format on

#include <cwctype>
#include <string>
#include <vector>

namespace {

// The AOA accessory interface, by the hardware IDs Windows gives it. The
// accessory PIDs are Google's AOA assignments; in every composite the
// accessory is interface 0 (VR-002 §5.4 confirms MI_00 on 2D01). 2D02/2D03
// are audio-only and carry no accessory interface.
const wchar_t* const kAccessoryIds[] = {
    L"USB\\VID_18D1&PID_2D00",
    L"USB\\VID_18D1&PID_2D01&MI_00",
    L"USB\\VID_18D1&PID_2D04&MI_00",
    L"USB\\VID_18D1&PID_2D05&MI_00",
};

// Set by tabbridge_set_inf_directory; empty means %windir%\INF.
std::wstring g_inf_directory;

std::wstring Upper(std::wstring value) {
  for (auto& c : value) {
    c = static_cast<wchar_t>(std::towupper(c));
  }
  return value;
}

std::wstring Trim(const std::wstring& value) {
  const size_t first = value.find_first_not_of(L" \t\r\n\"");
  if (first == std::wstring::npos) {
    return std::wstring();
  }
  const size_t last = value.find_last_not_of(L" \t\r\n\"");
  return value.substr(first, last - first + 1);
}

// An accessory hardware ID, exactly or with only a revision appended.
bool IsAccessoryId(const std::wstring& raw) {
  const std::wstring id = Upper(Trim(raw));
  for (const wchar_t* candidate : kAccessoryIds) {
    const std::wstring base(candidate);
    if (id == base) {
      return true;
    }
    // "USB\VID_18D1&PID_2D00&REV_0100" is the same single-interface device.
    if (base.find(L"&MI_") == std::wstring::npos &&
        id.rfind(base + L"&REV_", 0) == 0 &&
        id.find(L"&MI_") == std::wstring::npos) {
      return true;
    }
  }
  return false;
}

// INF files are UTF-16LE (with BOM) or 8-bit. Returns false if unreadable.
bool ReadInf(const std::wstring& path, std::wstring* text) {
  HANDLE file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                            nullptr, OPEN_EXISTING, 0, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return false;
  }
  std::string bytes;
  char buffer[8192];
  DWORD read = 0;
  while (ReadFile(file, buffer, sizeof(buffer), &read, nullptr) && read > 0) {
    bytes.append(buffer, read);
  }
  CloseHandle(file);

  if (bytes.size() >= 2 && static_cast<unsigned char>(bytes[0]) == 0xFF &&
      static_cast<unsigned char>(bytes[1]) == 0xFE) {
    text->assign(reinterpret_cast<const wchar_t*>(bytes.data() + 2),
                 (bytes.size() - 2) / sizeof(wchar_t));
  } else {
    text->assign(bytes.begin(), bytes.end());
  }
  return true;
}

struct Line {
  std::wstring section;  // upper-case, without brackets
  std::wstring text;     // comment stripped, trimmed
};

std::vector<Line> ParseInf(const std::wstring& text) {
  std::vector<Line> lines;
  std::wstring section;
  size_t start = 0;
  while (start < text.size()) {
    size_t end = text.find(L'\n', start);
    if (end == std::wstring::npos) {
      end = text.size();
    }
    std::wstring line = text.substr(start, end - start);
    start = end + 1;

    const size_t comment = line.find(L';');
    if (comment != std::wstring::npos) {
      line.resize(comment);
    }
    line = Trim(line);
    if (line.empty()) {
      continue;
    }
    if (line.front() == L'[') {
      const size_t close = line.find(L']');
      section = Upper(Trim(line.substr(1, close == std::wstring::npos
                                              ? std::wstring::npos
                                              : close - 1)));
      continue;
    }
    lines.push_back(Line{section, line});
  }
  return lines;
}

// True when `install` (or any decorated form, ".NT", ".NTamd64.Services",
// ...) pulls in WinUSB.
bool SectionUsesWinUsb(const std::vector<Line>& lines,
                       const std::wstring& install) {
  for (const Line& line : lines) {
    if (line.section != install && line.section.rfind(install + L".", 0) != 0) {
      continue;
    }
    const size_t equals = line.text.find(L'=');
    if (equals == std::wstring::npos) {
      continue;
    }
    const std::wstring key = Upper(Trim(line.text.substr(0, equals)));
    const std::wstring value = Upper(line.text.substr(equals + 1));
    if ((key == L"INCLUDE" || key == L"NEEDS" || key == L"ADDSERVICE") &&
        value.find(L"WINUSB") != std::wstring::npos) {
      return true;
    }
  }
  return false;
}

// True when this INF binds an accessory hardware ID to WinUSB. A models line
// is "desc = install-section, hwid[, compatid...]".
bool InfBindsAccessoryToWinUsb(const std::vector<Line>& lines) {
  for (const Line& line : lines) {
    const size_t equals = line.text.find(L'=');
    if (equals == std::wstring::npos) {
      continue;
    }
    const std::wstring right = line.text.substr(equals + 1);
    const size_t comma = right.find(L',');
    if (comma == std::wstring::npos) {
      continue;
    }

    bool accessory = false;
    size_t cursor = comma + 1;
    while (cursor <= right.size()) {
      size_t next = right.find(L',', cursor);
      if (next == std::wstring::npos) {
        next = right.size();
      }
      accessory = accessory || IsAccessoryId(right.substr(cursor, next - cursor));
      cursor = next + 1;
    }
    if (accessory &&
        SectionUsesWinUsb(lines, Upper(Trim(right.substr(0, comma))))) {
      return true;
    }
  }
  return false;
}

std::wstring InfDirectory() {
  if (!g_inf_directory.empty()) {
    return g_inf_directory;
  }
  wchar_t windows[MAX_PATH] = {0};
  const UINT length = GetWindowsDirectoryW(windows, MAX_PATH);
  if (length == 0 || length >= MAX_PATH) {
    return std::wstring();
  }
  return std::wstring(windows, length) + L"\\INF";
}

// The driver store: every published third-party package (oem*.inf). The
// in-box winusb.inf binds only by MS_COMP_WINUSB, which the accessory
// interface does not advertise (CF-3), so it is not a candidate.
tabbridge::AoaHostDriver ScanDriverStore() {
  const std::wstring directory = InfDirectory();
  if (directory.empty()) {
    return tabbridge::AoaHostDriver::kUnknown;
  }

  WIN32_FIND_DATAW found{};
  HANDLE search = FindFirstFileW((directory + L"\\oem*.inf").c_str(), &found);
  if (search == INVALID_HANDLE_VALUE) {
    // No third-party package at all is a complete answer; anything else is
    // not.
    return GetLastError() == ERROR_FILE_NOT_FOUND
               ? tabbridge::AoaHostDriver::kAbsent
               : tabbridge::AoaHostDriver::kUnknown;
  }

  tabbridge::AoaHostDriver result = tabbridge::AoaHostDriver::kAbsent;
  do {
    std::wstring text;
    if (!ReadInf(directory + L"\\" + found.cFileName, &text)) {
      result = tabbridge::AoaHostDriver::kUnknown;
      continue;
    }
    if (InfBindsAccessoryToWinUsb(ParseInf(text))) {
      result = tabbridge::AoaHostDriver::kPresent;
      break;
    }
  } while (FindNextFileW(search, &found));
  FindClose(search);
  return result;
}

std::vector<std::wstring> MultiSz(HDEVINFO set, SP_DEVINFO_DATA* device,
                                  DWORD property) {
  std::vector<std::wstring> values;
  wchar_t buffer[4096] = {0};
  if (!SetupDiGetDeviceRegistryPropertyW(
          set, device, property, nullptr, reinterpret_cast<BYTE*>(buffer),
          sizeof(buffer) - sizeof(wchar_t) * 2, nullptr)) {
    return values;
  }
  for (const wchar_t* p = buffer; *p != 0; p += wcslen(p) + 1) {
    values.emplace_back(p);
  }
  return values;
}

// Accessory interfaces this host has already seen, present or not. Their
// binding is ground truth for how Windows treats that device.
tabbridge::AoaHostDriver ScanDeviceNodes() {
  HDEVINFO set =
      SetupDiGetClassDevsW(nullptr, L"USB", nullptr, DIGCF_ALLCLASSES);
  if (set == INVALID_HANDLE_VALUE) {
    return tabbridge::AoaHostDriver::kUnknown;
  }

  tabbridge::AoaHostDriver result = tabbridge::AoaHostDriver::kAbsent;
  SP_DEVINFO_DATA device{};
  device.cbSize = sizeof(device);
  for (DWORD i = 0; SetupDiEnumDeviceInfo(set, i, &device); ++i) {
    bool accessory = false;
    for (const auto& id : MultiSz(set, &device, SPDRP_HARDWAREID)) {
      accessory = accessory || IsAccessoryId(id);
    }
    if (!accessory) {
      continue;
    }
    const auto service = MultiSz(set, &device, SPDRP_SERVICE);
    if (!service.empty() && Upper(service.front()) == L"WINUSB") {
      result = tabbridge::AoaHostDriver::kPresent;
      break;
    }
  }
  SetupDiDestroyDeviceInfoList(set);
  return result;
}

}  // namespace

namespace tabbridge {

AoaHostDriver ProbeAoaHostDriver() {
  const AoaHostDriver store = ScanDriverStore();
  const AoaHostDriver nodes = ScanDeviceNodes();
  if (store == AoaHostDriver::kPresent || nodes == AoaHostDriver::kPresent) {
    return AoaHostDriver::kPresent;
  }
  if (store == AoaHostDriver::kAbsent && nodes == AoaHostDriver::kAbsent) {
    return AoaHostDriver::kAbsent;
  }
  return AoaHostDriver::kUnknown;
}

}  // namespace tabbridge

extern "C" void tabbridge_set_inf_directory(const char* path) {
  if (path == nullptr || path[0] == 0) {
    g_inf_directory.clear();
    return;
  }
  const int size = MultiByteToWideChar(CP_UTF8, 0, path, -1, nullptr, 0);
  std::wstring wide(static_cast<size_t>(size), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, path, -1, &wide[0], size);
  wide.resize(wcslen(wide.c_str()));
  g_inf_directory = wide;
}
