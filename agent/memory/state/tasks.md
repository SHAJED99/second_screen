---
updated: 2026-12-13
scope: partial decomposition — stable-under-ADR work only
excluded gates: D-09 · D-10 · Q-03 · Q-05 · HW sweep · W-CLEAN · EV cert
---

# Tasks

## Tree

```
EPIC-00  Foundations                                    done
├── OPS-02  Flutter workspace, Windows + Android        done  b24990c
├── OPS-03  Native component skeleton + build wiring    done  aa5a005
└── OPS-04  Analyzer/lint + CI task runner              done  167e713

EPIC-01  Shared contracts                               done
├── SH-01  Connection axis types                        done
│   ├── SH-01a  Authorisation enum                      done  c4ba1f7
│   ├── SH-01b  Reachability enum                       done  4c1aba3
│   ├── SH-01c  TransportSession enum                   done  79917b7
│   ├── SH-01d  DeviceCapabilities                      done  10bdd06
│   └── SH-01e  HostCapabilities                        done  c9f8b98
├── SH-02  UnavailabilityReason enum                    done  345e523
├── SH-03  DeviceIdentity + DisplayMetrics              done  53ea275
└── SH-04  Native↔Dart channel schema                   done  f2acf59

EPIC-02  Device layer (ADB)                             done
├── BE-01  listDevices()                                done  91f8dfa
├── BE-02  readAuthorisation()                          done  ac5a13f
├── BE-03  readDisplayMetrics()                         done  1927a93
└── BE-11  APK install / verify / remove                done  9ab6a22

EPIC-03  Capability + connection                        done
├── BE-04  probeUhid()                                  done  4afac61
├── BE-05  probeAoa()                                   done  f9865aa
├── BE-06  CapabilityCache                              done  00c7718
├── BE-07  selectMode2Path()            pure            done  3a06175
├── BE-08  deriveModeAvailability()     pure            done  5498957
├── BE-09  ConnectionStateMachine                       done  2c951f3
│   └── BE-09a D-12 usb_connected / transport_failed      done  2fe4d94
├── BE-10  ReachabilityWatcher                          done  d5d184e
└── BE-12  resolutionOptions()          pure            done  dbeb8ff

EPIC-04  Windows UI shell                               done
├── FE-01  App shell + theme                            done  fa08e72
├── FE-02  Device card / list                           done  9ce9b10
├── FE-03  Connection status, incl. unreachable         done  75df9b2
├── FE-04  Mode availability + reason                   done  6528501
├── FE-05  Resolution dropdown                          done  e7d28a1
├── FE-06  Settings shell                               done  61cee56
└── FE-07  System tray                                  done  19de814

INT-01  Wire Flutter ↔ native, live device              done  9d4ad42  (INT-01a 643a31a)
INT-02  Guard test: no platform logic in Dart           done  2d158f6
INT-03  Phase 1 stabilization and test isolation        done
```

done · running · ready · blocked

## Blocks

Contract table rather than one block per task: 30 blocks would run past the
~200-line limit in `harness/conventions.md`. Fields are the same.
Contracts reach `agent/memory/map/contracts.md` via `/sync-map`, never by hand.

| id | in | out | pure | file (under `project/`) | test / done-when | req | depends |
|---|---|---|---|---|---|---|---|
| ~~OPS-02~~ **done** `b24990c` | — | Flutter workspace targeting Windows + Android | no | `flutter/` | analyze clean · tests pass · windows + apk built | ADR D-08 | — |
| ~~OPS-03~~ **done** `aa5a005` | — | native component skeleton + plugin boundary | no | `flutter/windows/`, `native/` | a no-op native call returns through the boundary | ADR D-08 | OPS-02 |
| ~~OPS-04~~ **done** `167e713` | — | analyzer + test runner wired | no | repo root | one command runs analyze + tests | conventions | — |
| ~~SH-01a~~ **done** `c4ba1f7` | — | `Authorisation` enum: UNKNOWN, UNAUTHORISED, AUTH_USB, AUTH_WIFI, AUTH_BOTH, REVOKED | yes | `flutter/lib/domain/connection/authorisation.dart` | all six values exist; exhaustive switch compiles | ADR §5 | OPS-02 |
| ~~SH-01b~~ **done** `4c1aba3` | — | `Reachability` enum: UNREACHABLE, USB_PRESENT, DISCOVERABLE, REACHABLE | yes | `…/reachability.dart` | four values; exhaustive switch | ADR §5, R-07 | OPS-02 |
| ~~SH-01c~~ **done** `79917b7` | — | `TransportSession` enum: NONE, CONNECTING, USB, WIFI, BOTH, FAILED | yes | `…/transport_session.dart` | six values | ADR §5 | OPS-02 |
| ~~SH-01d~~ **done** `10bdd06` | — | `DeviceCapabilities {uhid, aoa, renderer}` with their enums | yes | `…/device_capabilities.dart` | `uhid` has DENIED_POLICY; `aoa` has NO_HOST_DRIVER | ADR §5, R-01/02 | OPS-02 |
| ~~SH-01e~~ **done** `c9f8b98` | — | `HostCapabilities {displayDriver, inputCapture}` | yes | `…/host_capabilities.dart` | both fields present | ADR §5 | OPS-02 |
| ~~SH-02~~ **done** `408e21a` | — | `UnavailabilityReason` enum distinguishing uhidDeniedByPolicy, noHostUsbDriver, notConnected, noRenderer, noDisplayDriver, aoaUnsupported, usbRequired, capabilitiesUnknown | yes | `…/unavailability_reason.dart` | the three D-05 cases are distinct values; every state BE-07/BE-08 can reach has a reason | R-06, ADR D-05 | — |
| ~~SH-03~~ **done** `53ea275` | — | `DeviceIdentity {serial, manufacturer, model, release, sdk, buildId, abi}`, `DisplayMetrics {w, h, density}` | yes | `…/domain/device/` | round-trips to/from map | R-01, R-15 | OPS-02 |
| ~~SH-04~~ **done** `f2acf59` | the above types | channel method + event schema, versioned | no | `…/platform/contract.dart` + native header | schema doc and Dart side agree; unknown method → typed error | ADR D-08, R-17 | — |
| ~~BE-01~~ **done** `91f8dfa` | — | `List<DeviceIdentity>` | no | native device layer | with a device attached returns ≥1 with a non-empty serial; with none returns empty, not error | R-01 | — |
| ~~BE-02~~ **done** `ac5a13f` | serial | `Authorisation` | no | native device layer | unauthorised device → UNAUTHORISED, not an exception | R-07 | — |
| ~~BE-03~~ **done** `1927a93` | serial | `DisplayMetrics` | no | native device layer | returns the device's real w/h/density | R-15 | — |
| ~~BE-04~~ **done** `4afac61` | serial | `uhid` capability value | no | native capability layer | returns AVAILABLE or DENIED_POLICY; never throws on denial | R-01 | — |
| ~~BE-05~~ **done** `f9865aa` | serial | `aoa` capability value | no | native capability layer | returns a value for both bound and unbound host-driver states | R-02 | — |
| ~~BE-06~~ **done** `00c7718` | serial, capabilities | cached capabilities | no | native capability layer | second read performs no probe; entry invalidates when the device build id changes | R-04 | — |
| ~~BE-07~~ **done** `3a06175` | capabilities, transport | chosen path: UHID \| AOA \| none + reason | **yes** | native, pure | UHID available → UHID; UHID unavailable + AOA + USB → AOA; neither → none with reason | R-03, ADR D-05 | — |
| ~~BE-08~~ **done** `5498957` | the five axes | `{mode1: bool, mode2: bool, reasons}` | **yes** | native, pure | matches ADR §5 formulas exactly; **no persisted availability field exists** | R-05, R-06 | — |
| ~~BE-09~~ **done** `2c951f3` | axis events | next state | no | native connection layer | `AUTH_* ∧ UNREACHABLE` is representable and distinct from disconnected; every transition tagged auto-recoverable or needs-user | R-07, ADR N1/N5 | — |
| ~~BE-09a~~ **done** `2fe4d94` | axis events | next state, incl. D-12's two | no | native connection layer | USB attempt reaches `USB` on usb_connected, `FAILED` on transport_failed; q14 events unchanged | R-07, ADR D-12 | BE-09 |
| ~~BE-10~~ **done** `d5d184e` | — | reachability changes | no | native connection layer | USB attach → USB_PRESENT; mDNS sighting → DISCOVERABLE | R-07 | — |
| ~~BE-11~~ **done** `9ab6a22` | apk path, serial | installed \| failed(reason); plus isInstalled, remove | no | native device layer | installs an arbitrary test APK, reports version, removes it | R-08, R-09 | — |
| ~~BE-12~~ **done** `dbeb8ff` | `DisplayMetrics` | ordered list of aspect-locked resolutions | **yes** | native or Dart, pure | every option preserves the native ratio within tolerance; no free w/h path exists | R-15 | — |
| ~~FE-01~~ **done** `fa08e72` | — | app shell, theme, navigation | no | `flutter/lib/app/` | builds; no hardcoded colors or raw TextStyle | conventions | OPS-02 |
| ~~FE-02~~ **done** `9ce9b10` | `DeviceIdentity` | device card / list | no | `flutter/lib/features/devices/` | renders identity fields; empty state | F-19 | — |
| ~~FE-03~~ **done** `75df9b2` | axis state | status display | no | `…/features/status/` | *authorised but unreachable* renders distinctly from disconnected | R-07 | — |
| ~~FE-04~~ **done** `6528501` | availability + reasons | availability display | no | `…/features/status/` | each `UnavailabilityReason` renders a distinct message | R-06, F-33 | — |
| ~~FE-05~~ **done** `e7d28a1` | resolution options | dropdown | no | `…/features/second_screen/` | shows only generated options; **no width/height inputs**; selecting does not apply (gated) | R-15, R-16 | — |
| ~~FE-06~~ **done** `61cee56` | — | settings shell | no | `…/features/settings/` | renders; contains no monitor-arrangement controls | R-16 | — |
| ~~FE-07~~ **done** `19de814` | status | tray icon + menu | no | `…/features/tray/` | status, open dashboard, exit; app usable with window closed | F-20, M-11 | — |
| ~~INT-01~~ **done** `9d4ad42` | — | Flutter ↔ native wired | no | integration | with a real device: list, probe, cache, state and reasons all surface in the UI | R-01…R-07 | EPIC-02, EPIC-03, EPIC-04 |
| ~~INT-02~~ **done** `2d158f6` | — | guard test | no | integration | fails if Dart references a driver/USB/HID API directly | R-17, ADR D-08 | — |
| ~~INT-03~~ **done** | platform, device state | tray and dashboard, Android status screen | no | `flutter/`, `native/windows/` | USB and polling recover, Android skips desktop plugins, routine tests run without hardware | R-07…R-09, F-20 | INT-01, OPS-04 |
| ~~INT-04~~ **done** | UHID, USB adb | Input Only session and dashboard mode | no | `prototypes/usb_mirror/`, `flutter/`, `packaging/windows/` | pointer crosses to the phone and returns at the shared edge; keys do not reach Windows meanwhile | F-12…F-16, R-10, R-11 | D-10 and AOA fallback excluded |

## Explicitly NOT decomposed — gated

| area | requirement | gate |
|---|---|---|
| Mode 1 frame delivery, virtual display | R-14, R-19 | **D-09** |
| Renderer APK content (decode + present) | R-14 | **D-09** — BE-11 installs *an* APK; the APK itself is out of scope |
| Applying a chosen resolution to the driver | R-15 (apply half) | **D-09** |
| Mode 2 capture, edge FSM, elevation | R-10…R-13, R-20 | **D-10** |
| Transport selection | R-21 | **Q-03** |
| Codec / frame pipeline | R-22 | **Q-05** |
| Production AOA signing + INF install | R-18 | **EV cert**, VP-001 V2b |
| All performance targets | N-01…N-09 | **HW sweep** M1–M9 |

Prefixes: `FE-` Flutter UI · `BE-` native Windows · `SH-` shared contracts ·
`INT-` integration · `OPS-` build/scaffold · `EPIC-` parent, never implemented.
