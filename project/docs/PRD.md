---
updated: 2026-09-21
status: draft — scope updated by ADR decisions 2026-09-21
source: project/docs/BRD.md
decisions: project/docs/ADR.md
---

# PRD — TabBridge

Problem, in three lines:

1. An Android tablet next to a Windows PC cannot act as a second monitor without a third-party streaming tool, and cannot be driven by the PC's mouse and keyboard without a mirroring window to click into first.
2. The existing tools each solve one half — spacedesk gives a display but no native Android control; Mouse Without Borders crosses screen edges but only between Windows PCs; scrcpy controls Android but only through a focused window.
3. So the tablet stays idle, or the user juggles three tools and still has to click into a window before typing.

## Features

| feature | user | priority | in v1 |
|---|---|---|---|
| F-01 Device connection over USB | all | must | yes |
| F-02 Device connection over Wi-Fi/LAN | all | must | yes |
| F-03 Device discovery + pairing | all | must | yes |
| F-04 Connection state machine, visible from Windows | all | must | yes |
| F-05 Auto-connect and reconnect on drop | all | should | yes |
| F-06 **Mode 1** — Android registered as a Windows display | second-screen user | must | yes |
| F-07 **Mode 1** — Windows desktop streamed to and rendered on Android | second-screen user | must | yes |
| F-08 **Mode 1** — mouse + keyboard work on the second display | second-screen user | must | yes |
| F-09 Detect device display characteristics + native aspect ratio | second-screen user | must | yes |
| F-10 Resolution dropdown, aspect-ratio-locked options only | second-screen user | must | yes |
| F-11 Quality / frame-rate settings | second-screen user | should | yes |
| F-12 **Mode 2** — seamless edge crossing hands input to Android | control user | must | yes |
| F-13 **Mode 2** — mouse movement, L/R/M click, scroll, drag, press/release | control user | must | yes |
| F-14 **Mode 2** — keyboard text input into Android apps | control user | must | yes |
| F-15 **Mode 2** — modifier keys where technically possible | control user | should | yes |
| F-16 **Mode 2** — input returns to Windows on crossing back | control user | must | yes |
| F-17 Hotkey to temporarily suspend seamless control | control user | must | yes |
| F-18 Boundary behavior configuration | control user | should | yes |
| F-19 Windows dashboard — device card, mode controls | all | must | yes |
| F-20 System tray — status, mode toggles, reconnect, exit | all | must | yes |
| F-21 Start with Windows, minimize to tray, auto-start services | all | should | yes |
| F-22 Android client app — status, permissions, disconnect | all | must | yes |
| F-23 ADB/scrcpy device-control layer | internal | must | yes |
| F-24 Logging / debug mode | internal | should | yes |
| F-25 Notifications | all | could | no |
| F-26 Multiple Android devices | power user | could | no |
| F-27 File transfer, audio forwarding | power user | could | no |
| F-28 Android touch input forwarding | power user | could | no |
| F-29 Per-device profiles, automatic mode switching | power user | could | no |
| **F-30 Runtime capability probe (UHID / AOA / renderer)** | all | **must** | yes |
| **F-31 Automatic AOA fallback when UHID is unavailable** | all | **must** | yes |
| **F-32 Auto-install the Android renderer APK over ADB** | all | **must** | yes |
| **F-33 State the reason a mode is unavailable** | all | **must** | yes |
| F-34 Copied text shared both ways while connected | all | should | yes |

priority: `must` · `should` · `could`

### Mode split

Straight from BRD §19 — the two modes are exclusive on display, shared on input.

| | Mode 1 Second Screen | Mode 2 Seamless Control |
|---|---|---|
| Android shows | the Windows desktop | its own Android UI |
| Windows gains a display | yes | no |
| mouse + keyboard | on that display | cross the edge into Android |
| screen streaming | yes | no |
| resolution selection | yes | n/a |
| transport pressure | bandwidth | latency |

### Compatibility posture (ADR D-05)

TabBridge makes **no universal Android compatibility claim**. Support is
determined at runtime, per device:

| probe result | Mode 2 |
|---|---|
| UHID available | works, USB or Wi-Fi |
| UHID denied by OEM policy, AOA available, USB connected | works, **USB only** |
| neither | unavailable, with the reason shown (F-33) |

There is no fixed OEM or device support list, and no minimum Android version.
Platform requirements surface as runtime capabilities.

## Out of scope

| not doing | why |
|---|---|
| Monitor arrangement UI — left/right, top/bottom, extend/duplicate, main display, orientation | Windows Settings → System → Display already does it; duplicating it adds surface and confusion (BRD §13, §20) |
| Arbitrary aspect ratios | the device's panel has one native ratio; offering others means letterboxing or distortion (BRD §6) |
| Independent width/height control | same reason — the dropdown offers ratio-locked steps instead (BRD §6) |
| Mirroring Windows in Mode 2 | Mode 2's whole point is that Android keeps its own UI (BRD §20) |
| Any remote-control window as a prerequisite for input | the product principle is "move → cross edge → control", not "open → click → control" (BRD §7) |
| Duplicating Android system settings in the Windows app | Windows is the control centre for *TabBridge*, not for Android (BRD §20) |
| Multiple devices, file transfer, audio, touch forwarding | BRD §21 — future, not v1 |
| A published OEM/device support list | ADR D-05 — compatibility is probed at runtime, not promised in advance |
| Forking GPL components (Sunshine, Moonlight, Deskflow) | ADR D-01 — closed-source; GPL code is reference only |
| Headless Mode 1 rendering with no APK | ADR D-06 — the APK is auto-installed instead; the headless path was never demonstrated |

## Success

Derived from BRD §23. Each row is a thing a user can be observed doing; the
SRS turns these into checkable `done when` lines.

| metric | target |
|---|---|
| M-01 Mode 1 end-to-end | user connects a device, starts Second Screen, and Windows reports an additional display |
| M-02 Mode 1 usability | user drags a Windows application onto the Android display and works in it |
| M-03 Mode 1 resolution | user picks a resolution from the dropdown; the device's native aspect ratio is preserved in every option offered |
| M-04 Mode 1 arrangement | user positions the display via Windows Display Settings, with no TabBridge UI involved |
| M-05 Mode 2 crossing | user moves the cursor past the configured boundary and the Android cursor becomes active |
| M-06 Mode 2 control | user clicks, scrolls and drags in Android's own UI with the Windows mouse |
| M-07 Mode 2 typing | user types into an Android app with the Windows keyboard |
| M-08 Mode 2 return | user crosses back and regains Windows control |
| M-09 Mode 2 principle | M-05 … M-08 all happen without opening or focusing any remote-control window |
| M-10 Connection visibility | the current device state is readable from Windows at all times |
| M-11 Tray operation | the product is usable with the main window closed |
| M-12 Capability transparency | when a mode is unavailable, the UI states which capability is missing and why |
| M-13 Renderer install | the user reaches Mode 1 without manually installing an APK |

### Not yet quantified

These need numbers before the SRS can carry them as non-functional
requirements, and the numbers depend on open questions:

| metric | blocked on |
|---|---|
| Mode 1 latency and frame rate | Q-03 transport, Q-05 codec |
| Mode 1 maximum usable resolution | Q-05 codec, device hardware decode |
| Mode 2 input latency (the figure that decides whether it *feels* seamless) | Q-03 transport |
| Reconnect time after a Wi-Fi drop | Q-03 transport |
| Onboarding steps to first connection | Q-04 whether USB debugging is required |

## Open questions

Research closed 2026-09-21 (`project/docs/research/README.md`). What remains
is not research:

| | |
|---|---|
| architecture decisions | `ADR.md` D-01 - D-08, product-owner input required |
| the numbers above | `validation-plan.md` M1-M9, one hardware sweep |
