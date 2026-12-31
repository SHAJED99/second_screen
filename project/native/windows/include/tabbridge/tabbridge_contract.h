// The native<->Dart channel schema (SH-04).
//
// This header and project/flutter/lib/platform/contract.dart are two halves of
// one contract: the same version, the same method names, the same event names.
// contract_test.dart parses this file and fails if they drift apart, so edit
// both together or not at all.
//
// Names only. Payloads are the accepted domain types (SH-01, SH-02, SH-03)
// carried as maps; this file deliberately does not restate their fields, so
// there is one definition of each and no second place to forget to update.
//
// ADR D-08 / R-17: Dart calls these and nothing else. A method that would let
// Flutter reach a driver, a USB handle or a HID device directly does not
// belong here.

#ifndef TABBRIDGE_CONTRACT_H
#define TABBRIDGE_CONTRACT_H

// Bumped whenever a method or event is added, removed or changes meaning.
// Both sides exchange it via TABBRIDGE_METHOD_VERSION before anything else.
#define TABBRIDGE_CONTRACT_VERSION 1

// --- methods: Dart calls native -------------------------------------------
// Each one is owned by the task named beside it; SH-04 declares the name, that
// task supplies the behaviour.

#define TABBRIDGE_METHOD_VERSION              "contract.version"            // SH-04
#define TABBRIDGE_METHOD_DEVICES_LIST         "devices.list"                // BE-01
#define TABBRIDGE_METHOD_DEVICES_AUTH         "devices.authorisation"       // BE-02
#define TABBRIDGE_METHOD_DEVICES_METRICS      "devices.displayMetrics"      // BE-03
#define TABBRIDGE_METHOD_PROBE_UHID           "capabilities.probeUhid"      // BE-04
#define TABBRIDGE_METHOD_PROBE_AOA            "capabilities.probeAoa"       // BE-05
#define TABBRIDGE_METHOD_CAPABILITIES_CACHED  "capabilities.cached"         // BE-06
#define TABBRIDGE_METHOD_MODE2_SELECT_PATH    "mode2.selectPath"            // BE-07
#define TABBRIDGE_METHOD_AVAILABILITY_DERIVE  "availability.derive"         // BE-08
#define TABBRIDGE_METHOD_APK_INSTALL          "apk.install"                 // BE-11
#define TABBRIDGE_METHOD_APK_IS_INSTALLED     "apk.isInstalled"             // BE-11
#define TABBRIDGE_METHOD_APK_REMOVE           "apk.remove"                  // BE-11
#define TABBRIDGE_METHOD_RESOLUTION_OPTIONS   "display.resolutionOptions"   // BE-12

// --- events: native pushes to Dart ----------------------------------------

#define TABBRIDGE_EVENT_REACHABILITY_CHANGED  "reachability.changed"        // BE-10
#define TABBRIDGE_EVENT_CONNECTION_TRANSITION "connection.transition"       // BE-09

// --- errors ---------------------------------------------------------------
// Returned as the error code when Dart calls a method this build does not
// know. The Dart side raises UnknownContractMethod for the same condition.

#define TABBRIDGE_ERROR_UNKNOWN_METHOD        "contract.unknownMethod"

#endif  // TABBRIDGE_CONTRACT_H
