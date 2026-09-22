// BE-11 — APK install, verify and remove over adb (R-08, R-09, ADR D-06).
//
// D-06 installs the renderer APK automatically, and R-09 keeps that install
// visible and revocable. Which APK is the renderer is D-09's question; this
// layer installs whatever it is given and knows no package by name.
//
// Structured results cross as JSON per ADR D-11. NULL means adb could not be
// run; every other outcome, failure included, is an answer.

#ifndef TABBRIDGE_APK_H_
#define TABBRIDGE_APK_H_

#include "tabbridge/tabbridge_json.h"
#include "tabbridge/tabbridge_native.h"

#ifdef __cplusplus
extern "C" {
#endif

// Installs the APK at `apk_path` on `serial`, replacing an installed copy.
//
//   {"installed":true}
//   {"installed":false,"reason":"INSTALL_FAILED_VERSION_DOWNGRADE"}
//
// `reason` is Android's own failure code when it gave one, otherwise adb's
// last line verbatim. NULL when adb could not be run or an argument was
// missing. Caller frees with tabbridge_free_string.
TABBRIDGE_API char* tabbridge_apk_install(const char* serial,
                                          const char* apk_path);

// Whether `package` is installed on `serial`, and at which version:
//
//   {"installed":true,"versionName":"1.0.0","versionCode":1}
//   {"installed":false}
//
// NULL when adb could not be run, the serial did not answer, or an argument
// was missing. Caller frees with tabbridge_free_string.
TABBRIDGE_API char* tabbridge_apk_installed_version(const char* serial,
                                                    const char* package);

// Removes `package` from `serial` (R-09). 1 when removed; 0 when it was not
// removed — Android refused, it was not installed, or the device did not
// answer; TABBRIDGE_APK_FAILED when adb could not be run or an argument was
// missing.
TABBRIDGE_API int32_t tabbridge_apk_remove(const char* serial,
                                           const char* package);

#define TABBRIDGE_APK_FAILED (-1)

#ifdef __cplusplus
}  // extern "C"
#endif

#endif  // TABBRIDGE_APK_H_
