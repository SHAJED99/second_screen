---
updated: 2026-09-21
status: analysis
question: Q-01
---

# Mode 2 — how Windows input reaches Android natively

Analysis only. No decision taken, nothing implemented.

Mode 2 has no video at all. It is two separate problems joined by a transport:
**take input away from Windows**, and **inject it into Android as if from real
hardware** (BRD §7–§9).

```
Windows mouse/keyboard ─► capture + swallow ─► edge state machine ─► transport ─► inject ─► Android pointer
                                 ▲                                                              
                                 └── cursor pinned; crossing back releases ──────────────────────
```

## Part A — capturing input on Windows

| # | approach | swallows input | elevated apps | dependency |
|---|---|---|---|---|
| B1 | `WH_MOUSE_LL` / `WH_KEYBOARD_LL`, return 1 to consume | yes | **no**, unless the hook process is elevated | none — pure Win32 |
| B2 | Raw Input `WM_INPUT` + `RIDEV_NOLEGACY` | yes, per device | no | none; gives clean relative deltas |
| B3 | Interception — kernel filter driver | yes, most robust | yes | another signed driver to ship |
| B4 | B1/B2 running in a **SYSTEM service** | yes | yes | service install, added attack surface |

**The elevation trap.** A normal-integrity process cannot swallow input headed
for an elevated window. Cross the edge while Task Manager has focus and the
cursor escapes back to Windows. This is exactly why Mouse Without Borders ships
an optional *Use Service* mode running as SYSTEM — and Microsoft documents the
added security risk of doing so.

Supporting pieces, whichever is chosen:

| need | mechanism |
|---|---|
| keep the real cursor from moving | `ClipCursor` to a 1px rect, or warp-to-centre each frame |
| hide the Windows cursor | blank cursor while remote |
| relative deltas, not screen coords | Raw Input (B2) is cleaner than hooks here |
| panic release (BRD §12 hotkey) | global hotkey, registered outside the swallow path |

## Part B — injecting input into Android

| # | approach | real pointer | needs USB | needs ADB | Android ver | note |
|---|---|---|---|---|---|---|
| C1 | scrcpy server, SDK injection (shell UID) | via app-level events | no | yes, to start | 5.0+ | the scrcpy default path |
| C2 | **UHID over ADB** — device sees a real HID mouse/keyboard | yes | no | yes, to start | ~11+ | works wirelessly and while mirroring |
| C3 | **AOAv2 HID** over USB | yes | **yes** | no | broad | PC enumerates as a physical HID device |
| C4 | Own app + **Shizuku** (shell-UID service, no root) | yes | no | once, to start Shizuku | 11+ wireless pairing | what Input Leaf does |
| C5 | Accessibility service, dispatched gestures | **no** | no | no | broad | no cursor, high latency, coarse |
| C6 | `INJECT_EVENTS` permission directly | yes | — | — | — | **unavailable** — system-signature only |

C6 is the clean answer and Android will not give it to us. Everything else is a
way around that single wall: borrow shell UID (C1/C2/C4) or pretend to be
hardware (C3).

**C2 and C3 are the ones that satisfy the BRD.** Only a real HID device makes
Android show its own pointer and handle modifier keys and text properly —
which is what "the Android cursor becomes active" (BRD §7) actually means.
C5 cannot produce a cursor at all and should be treated as disqualified, not
as a fallback.

## The onboarding cost — this is Q-04, and it is unavoidable

| path | what the user must do once |
|---|---|
| C1 / C2 | enable Developer Options → USB debugging; authorise the PC |
| C3 | nothing — plug in a cable |
| C4 | install Shizuku; start it via USB debugging or wireless pairing (Android 11+) |

Every wireless path requires USB debugging at least once. **There is no
consumer-clean wireless route.** C3 (USB, AOA) is the only zero-setup option
and it costs the cable.

## Prior art — Mode 2 already exists in the open

| stack | what it proves | licence |
|---|---|---|
| **Input Leap / Deskflow + Input Leaf** (Android client) | edge-crossing PC→Android, Shizuku injection, "no perceptible lag" claimed | GPL-2 |
| **leap-scrcpy** | Deskflow client for Android built on scrcpy | check repo |
| scrcpy `--mouse=uhid` / `--keyboard=uhid`, OTG mode | the injection half, production quality | Apache-2.0 |
| Mouse Without Borders | the capture + edge half, incl. the SYSTEM-service answer | MIT |

Mode 2 is substantially **less novel than the BRD assumes** — it is close to a
solved problem. The differentiator is not Mode 2 alone; it is having Mode 1 and
Mode 2 in one product with one pairing flow.

Licence note: Input Leap/Deskflow are GPL-2, so the same viral constraint as
Mode 1 applies. scrcpy is Apache-2.0 and safe to build on commercially; ADB is
AOSP Apache-2.0.

## Performance

| figure | status |
|---|---|
| input latency over LAN | must measure — this is *the* number that decides whether Mode 2 feels seamless |
| USB (AOA/ADB) vs Wi-Fi jitter | must measure — jitter matters more than mean latency for pointer feel |
| edge-crossing detection cost | negligible; a hook callback and a comparison |

Mode 2's transport wants small packets, low jitter, no head-of-line blocking —
the opposite of Mode 1's bandwidth appetite. That asymmetry is the substance of
Q-03, and it argues for two transports rather than one.

## What this implies for Q-02

Capture is Win32 hooks or Raw Input, possibly a SYSTEM service, possibly a
second kernel driver. On the Android side, C2/C3/C4 all need a shell-UID or HID
layer written in Java/Kotlin or native — not Flutter. Flutter's honest scope
here is the dashboard and the Android status screen.
