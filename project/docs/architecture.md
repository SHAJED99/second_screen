---
updated: 2026-09-22
status: accepted — follows ADR.md; D-09 and D-10 remain
---

# Architecture — TabBridge

Decisions and evidence: `ADR.md`. This file is the planned shape. The released app
still uses the Python engine described in `development.md`.

## Shape

```mermaid
flowchart TB
  subgraph WIN["Windows application"]
    UI["Flutter UI — dashboard, tray, settings, resolution, status"]
    CONTRACT["Capability / state contract (native ⇄ Dart)"]
    DEV["Device — adb, libusb, discovery, auth, capability probe"]
    DISP["Display — IddCx virtual monitor, frame acquire, encode"]
    INP["Input — capture + swallow, edge FSM, UHID + AOA injection"]
    CONN["Connection / capability — 5 axes, derived availability"]
  end
  subgraph AND["Android device"]
    APK["TabBridge APK — fullscreen renderer + status UI"]
    SYS["Android system input — real HID pointer"]
  end
  UI --> CONTRACT
  CONTRACT --> CONN
  CONN --> DEV
  DEV --> DISP
  DEV --> INP
  DISP -->|"encoded frames — Mode 1"| APK
  INP -->|"HID reports — Mode 2"| SYS
  CONN <-->|"USB · Wi-Fi · ADB"| AND
```

Mode 1 and Mode 2 are exclusive on video: Mode 2 has no frame path at all.

## Stacks

| stack | path | responsibility |
|---|---|---|
| flutter | `project/flutter/` | Windows dashboard, tray, settings; Android APK UI — **UI only** (D-08) |
| native (Windows) | `project/native/windows/` | IddCx driver integration, frame path, encoder, input hooks, UHID/AOA, WinUSB/libusb |
| native (Android) | to be created | decode and fullscreen present inside the APK |

**Binding (D-08): no platform-driver logic in Dart.** Flutter consumes the
capability/state contract and issues intents.

## Data flow — Mode 1

| step | where | note |
|---|---|---|
| 1 | Windows | IddCx virtual monitor created; Windows treats it as a real display |
| 2 | Windows | frames acquired — swapchain or Desktop Duplication, **pending D-09** |
| 3 | Windows | encode — codec pending measurement |
| 4 | transport | USB or Wi-Fi |
| 5 | Android | APK decodes and presents fullscreen |

## Data flow — Mode 2

| step | where | note |
|---|---|---|
| 1 | Windows | capture and swallow mouse/keyboard; edge FSM detects the crossing |
| 2 | Windows | capability probe selects the path: UHID, else AOA over USB |
| 3 | transport | HID reports |
| 4 | Android | injected as a **physical HID device**; native UI keeps its own pointer |

## Capability probe (D-05)

```
uhid AVAILABLE                                  → UHID
uhid unavailable, aoa AVAILABLE, transport USB  → AOA
neither                                         → Mode 2 unavailable, reason stated
```

No hardcoded OEM list. No universal-compatibility claim.

## Contracts

The seam is the **connection/capability contract** — `ADR.md` §5. Five
orthogonal axes; mode availability derived, never stored, so the UI can always
say *why* a mode is unavailable.

Across the C ABI (**D-11**): scalars are packed ints; structured payloads are
UTF-8 JSON strings that native allocates and Dart frees. `NULL` means failure,
never an empty result. The JSON carries SH-04's field names unchanged.

A transport attempt ends in `usb_connected` or `transport_failed` (**D-12**).
Until Q-03 is measured, an authorised live adb USB link is the provisional
`USB` session — a placeholder for the channel, not the Mode 2 transport.

## Signing (D-01)

| artefact | requirement |
|---|---|
| IddCx display driver | EV certificate, attestation signing; shipped in our installer |
| WinUSB INF for AOA accessory VID/PID | same signing plan |
| Android APK | ordinary APK signing; auto-installed over ADB (D-06) |

## Decisions

`ADR.md` and `agent/memory/knowledge/decisions.md`. Open: **D-09** frame path,
**D-10** input-capture elevation. Transport and codec stay measurement-gated.
