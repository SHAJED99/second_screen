---
updated: 2026-09-21
status: partial — functional rows opened by ADR decisions; numbers await the sweep
source: project/docs/PRD.md + project/docs/ADR.md
---

# SRS — TabBridge

Every `done when` becomes a task's `test:` line, so only checkable rows are
written. Rows whose criterion depends on a measurement or an open decision are
listed as `pending` with what unblocks them — never with a guessed value.

## Functional — unblocked by the ADR

| ID | requirement | done when | feature |
|---|---|---|---|
| R-01 | Probe UHID availability on connect | probe returns `AVAILABLE` or `DENIED_POLICY` for a connected device; result cached per device | F-30 |
| R-02 | Probe AOA availability on connect | probe returns `AVAILABLE`, `NO_HOST_DRIVER` or `UNSUPPORTED` | F-30 |
| R-03 | Select the Mode 2 path by the D-05 rule | UHID when available; else AOA when USB connected; else unavailable | F-31 |
| R-04 | Cache capability results per device | a second connect performs no re-probe; `DENIED_POLICY` persists until the OS build string changes | F-30 |
| R-05 | Derive mode availability, never store it | no persisted `mode_available` field exists; availability is computed from the five axes | F-33 |
| R-06 | State the reason a mode is unavailable | UI shows which capability is missing, distinguishing OEM-denied UHID from missing USB driver from not connected | F-33 |
| R-07 | Model *authorised but unreachable* | after an Android reboot on Wi-Fi, state is authorisation-retained + unreachable, not "disconnected" | F-04 |
| R-08 | Auto-install the renderer APK over ADB | user reaches Mode 1 with no manual APK install | F-32 |
| R-09 | Keep APK install user-visible and revocable | the install is surfaced, and the APK can be removed | F-32 |
| R-10 | Real system pointer in Mode 2 | Android renders its own pointer; no TabBridge window is focused or present | F-12 |
| R-11 | No remote-control window in Mode 2 | no video surface exists in Mode 2 | F-12 |
| R-12 | Return input to Windows on crossing back | crossing the boundary back restores Windows input | F-16 |
| R-13 | Hotkey suspends seamless control | a global hotkey releases input regardless of cursor position | F-17 |
| R-14 | Windows reports an additional display in Mode 1 | Windows Display Settings lists the device as a monitor | F-06 |
| R-15 | Offer only aspect-ratio-locked resolutions | every offered option matches the device's native ratio | F-10 |
| R-16 | Leave arrangement to Windows | no TabBridge UI for position, extend/duplicate, main display or orientation | F-06 |
| R-17 | No platform-driver logic in Dart | Flutter calls only the capability/state contract | ADR D-08 |
| R-18 | Ship signed driver artefacts | the IddCx driver and the WinUSB INF install without disabling driver signature enforcement | ADR D-01 |

## Functional — still blocked

| ID | requirement | blocked on |
|---|---|---|
| R-19 | Mode 1 frame acquisition path | ADR **D-09** — swapchain vs Desktop Duplication |
| R-20 | Input capture coverage of elevated windows | ADR **D-10** — user process vs SYSTEM service |
| R-21 | Transport selection per mode | measurement — M1, M2, M3, M5, M9 |
| R-22 | Codec and frame pipeline | measurement — M6, M7, M8 |

## Non-functional — all pending measurement

No targets are written until the sweep produces numbers
(`validation-plan.md`).

| ID | requirement | done when | blocked on |
|---|---|---|---|
| N-01 | Mode 2 input latency, USB | _pending_ | M1 |
| N-02 | Mode 2 input latency, Wi-Fi | _pending_ | M2 |
| N-03 | Mode 2 input jitter, p95/p99 | _pending_ | M3 |
| N-04 | Mode 1 glass-to-glass latency | _pending_ | M8 |
| N-05 | Mode 1 sustained frame rate | _pending_ | M7 |
| N-06 | Mode 1 maximum resolution | _pending_ | M6 |
| N-07 | Reconnect time after Wi-Fi drop | _pending_ | M5 |
| N-08 | Bandwidth, static vs scrolling desktop | _pending_ | M9 |
| N-09 | Capability probe duration on connect | _pending_ | M4 |

## Explicit non-requirements

| | why |
|---|---|
| a minimum Android version | ADR D-03 — surfaced as runtime capability instead |
| an OEM/device support list | ADR D-05 — probed, not promised |
| universal Android compatibility | ADR C3 |
| wireless Mode 2 on every device | ADR D-04 — USB-only is acceptable where UHID is denied |

No paragraphs. Explanations live in `agent/memory/knowledge/decisions.md`.
