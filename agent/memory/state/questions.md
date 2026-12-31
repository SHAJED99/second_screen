---
updated: 2026-09-22
---

# Open questions

Research is **closed** (`project/docs/research/README.md`). Six architecture
decisions were made on 2026-09-21 and are recorded in `project/docs/ADR.md`.
What remains is listed below - none of it is a research question.

## Decided 2026-09-21

| id | was | outcome |
|---|---|---|
| Q-02 | Flutter or native Windows shell? | **ADR D-08** - Flutter for UI, native for all OS-level work |
| Q-04 | Is ADB/USB debugging required? | **ADR D-03/D-05** - surfaced as a runtime capability; AOA needs none |
| Q-06 | Open or closed source? | **ADR D-01** - closed-source, proprietary |
| Q-07 | Mode 2 injection path? | **ADR D-07** - both UHID and AOA |
| Q-08 | Real UHID support floor? | **ADR D-05** - no list; probed at runtime, validated on hardware |
| Q-09 | Is an Android app required? | **ADR D-06** - yes, auto-installed over ADB |
| Q-10 | Headless Mode 2? | answered yes, but **D-06/D-07** make it moot as a design |
| Q-11 | Reboot/reconnect model | modelled; accepted as **ADR C6** |
| Q-12 | Headless Mode 1 rendering? | **ADR D-06** - struck as primary; APK instead |
| Q-13 | AOA on Windows? | kept via **D-07**; the WinUSB INF is in the D-01 signing plan; validate V1-V6 |
| Q-14 | Connection state model | adopted as the **ADR §5** contract |

## Open

| id | item | kind | blocks | resolved by |
|---|---|---|---|---|
| D-09 | Mode 1 frame path: adopt VDD (DDA) or build our own IddCx driver (swapchain) | decision | R-19, display layer build | partly M8, partly appetite for driver maintenance; evidence procedure `validation/VP-002-d09-mode1-gate.md` (not executed) |
| D-10 | Input capture: user-process hooks or a SYSTEM service | decision | R-20, elevated-window coverage | deferrable to implementation; decide before Mode 2 is called complete |
| Q-03 | Transport per mode | measurement-gated | R-21, N-01/02/03/05/07/08 | hardware sweep M1, M2, M3, M5, M9 |
| Q-05 | Codec and frame pipeline | measurement-gated | R-22, N-04/05/06 | hardware sweep M6, M7, M8 |
| HW | The validation sweep itself | execution | all non-functional rows | `project/docs/validation-plan.md`; needs devices + a clean Windows image |
| EV | EV certificate + signing infrastructure for the display driver and the AOA WinUSB INF | procurement (ADR D-01, C1) | R-18, VP-001 V2b, production AOA INF install | procuring the certificate - not procured (validation register) |

Nothing here is a research question. No new ones will be opened without a new
blocking technical finding.

## ADB-BIN — resolved 2026-09-22

Closed by the product owner. Platform-Tools **36.0.0** pinned in
`project/packaging/adb/platform-tools.lock.json`, fetched and checksum-verified
by `fetch-adb.ps1`, never committed; the Apache-2.0 notice installs beside the
executable. Full write-up: `project/packaging/README.md`.

BE-01, BE-02, BE-03, BE-04, BE-05, BE-06, BE-10 and BE-11 were unblocked by
it and are now complete, each validated on the attached devices (commits in
`tasks.md`). The HW sweep is a separate item and stays open above.

## AOA-PROBE - opened and resolved 2026-09-22 (BE-05, f9865aa)

Resolved by the product owner: never stop adb to probe; device and host
halves kept separate; NO_HOST_DRIVER only when absence is established; no
OWNED_BY_OTHER; Wi-Fi serials stay UNKNOWN. Implemented as documented in
`tabbridge_probe.h` and `tabbridge_aoa_host.h`. Original write-up:

BE-05 must return `AVAILABLE` / `NO_HOST_DRIVER` / `UNSUPPORTED`. The only
documented probe (VR-002, `p11-aoa-trigger.ps1`) sends `GET_PROTOCOL` on EP0
through the WinUSB-bound **ADB interface**, which the adb server holds
exclusively. Re-run 2026-09-22 with adb running, read-only `-Probe`:
`RESULT: OPEN_FAILED win32=5`. VR-002 only worked after `adb kill-server`.

| gap | why the docs do not settle it |
|---|---|
| G1 reaching EP0 | killing adb drops every device, Wi-Fi sessions included (N4); no documented alternative route |
| G2 `NO_HOST_DRIVER` | no operational definition; the signed accessory INF does not exist yet (R-18, EV cert) |
| G3 accessory held by another app | CF-5 on D3 (spacedesk); P-CAP-1 `OWNED_BY_OTHER` is proposed, not accepted |
| G4 Wi-Fi-only device | AOA is USB-only; no documented value for "not probeable over this transport" |

Options for G1: (a) probe only before adb claims the device or with adb
stopped; (b) infer AOA support device-side over adb (e.g. accessory gadget
function present) and probe the host driver separately; (c) defer the probe
to the moment AOA is actually started. Each changes the probe contract.

## INT-TRANSPORT - opened and resolved 2026-09-22 (ADR D-12)

Resolved by the product owner with option (a): `usb_connected` and
`transport_failed` added (BE-09a, 2fe4d94); an authorised live adb USB link
is the provisional `USB` session. Q-03 stays open. Original write-up:

INT-01 must surface state and reasons for a real device. Both key off the
transport axis (BE-08 formulas; FE-03 `classify`), and the accepted model
cannot produce a live USB transport:

| gap | evidence |
|---|---|
| T1 no "channel up" / "timeout" events | q14 diagram has `Connecting --> Connected: channel up` and `--> Failed: timeout`; its event table, and so BE-09's 15 `ConnectionEvent`s, has neither. `usbAttached` sets `CONNECTING`; nothing sets `USB` |
| T2 what the live channel is | transport selection is Q-03 (measurement-gated, R-21). Unstated whether an authorised adb link (`adb devices` = `device`) counts as `USB`/`WIFI` meanwhile |

Consequence without a decision: a USB-attached Xiaomi with UHID `AVAILABLE`
would read "Mode 2 unavailable - not connected". Options: (a) add
`usbConnected` + `transportFailed` events to SH-01/BE-09 and treat an adb
`device` link as the channel until Q-03; (b) treat the adb link as transport
directly, outside the event machine; (c) keep INT-01 blocked until Q-03.
