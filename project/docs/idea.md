---
updated: 2026-09-21
status: draft
---

# Idea — TabBridge

Source of record for scope: the BRD supplied at init. Anything below that
contradicts the BRD is wrong — fix it here.

## 1. Understand

| | |
|---|---|
| problem | An Android tablet sitting next to a PC is dead weight: it cannot serve as a second monitor, and controlling it means opening a mirroring window and clicking into it first. |
| who has it | Developers, power users, content creators, designers, multitaskers who own an Android phone/tablet and a Windows PC. |
| why now | The pieces exist separately (spacedesk, Mouse Without Borders, scrcpy/ADB) but nothing combines second-display and seamless edge-crossing input in one Windows-first product. |
| one line | Use an Android phone or tablet as a Windows second display, and drive Android with the Windows mouse and keyboard by crossing the screen edge. |

### The two modes

| | Mode 1 — Second Screen | Mode 2 — Seamless Control |
|---|---|---|
| Android shows | the Windows desktop | its own Android UI |
| Windows sees | an extra display | no extra display |
| input | mouse + keyboard on that display | mouse + keyboard cross the edge into Android |
| transport need | high bandwidth | low latency |

### Core principle

Windows controls the experience; Android is the display and interaction
endpoint. The Android app stays minimal — connection, status, permissions.

## 2. Prior art

| candidate | how it works | mismatch | verdict |
|---|---|---|---|
| spacedesk | Android as a Windows second display over LAN | display only — no seamless input into Android's own UI | BUILD |
| Mouse Without Borders | one mouse/keyboard across several Windows PCs | Windows-to-Windows only; no Android target, no display | BUILD |
| scrcpy + ADB | mirrors and controls Android from a window | requires focusing a remote-control window; Android is not a Windows display | FORK — reuse as the device-control layer |
| Deskreen / Duet / Splashtop | commercial second-screen apps | closed, no seamless-input mode, licensing | BUILD |

The edge is the combination: one product where the tablet is *either* a
Windows monitor *or* a natively-driven Android device, chosen from Windows,
with no remote-control window in either case.

## 3. Requirement flow

| layer | needs |
|---|---|
| hardware | Windows 10/11 PC; Android phone/tablet; USB cable and/or shared Wi-Fi LAN |
| software | Windows app (controller, tray, display engine, input engine, ADB/scrcpy layer); Android app (client); Android USB debugging or a pairing path |
| data | device identity + pairing state; device display characteristics (native resolution, aspect ratio, density); chosen resolution/quality; per-device settings; connection state machine; live frame stream (Mode 1); input event stream (Mode 2) |

## 4. Feasibility

| check | answer |
|---|---|
| technically possible | Mode 1 needs a Windows **indirect display driver** (IddCx) so Windows itself reports an extra monitor — that is the hard, un-Flutter-able part. Mode 2 needs a low-level mouse/keyboard hook plus cursor confinement, and injection into Android via ADB/scrcpy's input path. Both are proven separately; integration is the work. |
| value worth the cost | Yes — replaces two or three tools with one, and the seamless-input mode has no direct equivalent. |
| time estimate | Not yet estimated. Blocked on the display-driver and transport decisions below. |
| legal / store rules | scrcpy is Apache-2.0 and ADB is part of the Android SDK platform-tools — redistributable with attribution; confirm terms before bundling. A Windows display driver needs signing for unsigned-driver-free installation. Not a Play Store blocker, but distribution of the driver must be planned. |

**Verdict:** `GO` — with the open questions below resolved before architecture
is baselined.

## 5. Open questions carried into the PRD/architecture phase

These are recorded in `agent/memory/state/questions.md`.

| # | question | why it matters |
|---|---|---|
| 1 | Indirect display driver: write our own IddCx driver, or is there a licensable/open one? | Decides whether Mode 1 is weeks or months, and whether driver signing is in scope. |
| 2 | Is Flutter the right shell for the Windows app, given the driver, tray, global hooks and video decode all live in native code? | Flutter on Windows can host this via FFI/plugins, but the native surface is large. |
| 3 | Transport per mode — scrcpy's existing channel, a custom TCP/UDP path, or both? | Mode 1 wants bandwidth, Mode 2 wants latency; they may not share a transport. |
| 4 | Is ADB/USB debugging required for normal users, or is there a pairing path that avoids it? | Requiring developer mode on the tablet is a significant adoption cost. |
| 5 | Codec and frame pipeline for Mode 1 (H.264/H.265, hardware encode on Windows, hardware decode on Android)? | Determines achievable resolution and frame rate. |

## 6. Non-goals for v1

Taken from BRD §20 — do not let these creep in:

- replacing or duplicating Windows Display Settings (arrangement, extend/duplicate, main display, orientation)
- arbitrary aspect ratios or independent width/height control
- mirroring Windows in Seamless Control mode
- any remote-control window as a prerequisite for input
- duplicating Android system settings inside the Windows app
- multiple devices, clipboard sync, file transfer, audio forwarding (BRD §21 — future)
