---
updated: 2026-09-21
status: analysis
question: Q-10
---

# Q-10 — can Mode 2 run with no Android APK?

**Short answer: yes, and it is already shipping in someone else's product.**
No spike is needed to establish feasibility; one is needed to establish
*coverage on our devices*, and that is Q-08's matrix, not a new exercise.

> Scope note: Q-10 as logged in `q09-android-client.md` asked whether a pushed
> process can *render* (Mode 1). This document answers the Mode 2 form of the
> question. The Mode 1 rendering question is untouched and is re-filed as Q-12.

## 1. Confirmed by documentation / source

| fact | source |
|---|---|
| UHID needs only shell UID, no APK, no root | AOSP `shell.te`, scrcpy implementation |
| AOA needs **no adb and no USB debugging at all** | scrcpy `doc/otg.md` — "only physical keyboard, mouse and gamepad simulation", no adb |
| AOA is **USB only**; no Wi-Fi | same |
| AOA in OTG mode disables video and audio by design | same |
| UHID works over USB *and* Wi-Fi | UHID is device-local; transport only carries commands |
| The device gets a real system pointer in both | both present as physical HID devices |

## 2. Demonstrated by existing projects — the decisive evidence

scrcpy ships **both** headless paths today:

| path | command | APK on device | adb | transport |
|---|---|---|---|---|
| UHID, input only | `scrcpy --no-video --no-audio --keyboard=uhid --mouse=uhid` | none | yes | USB or Wi-Fi |
| AOA, input only | `scrcpy --otg` | none | **no** | USB only |

This is not an approximation of Mode 2 — it *is* Mode 2's input half, running
in production, with nothing installed on the device. The BRD's assumption that
Mode 2 needs an Android app is disproven by a shipping tool.

What this demonstrates against the checklist:

| requirement | status |
|---|---|
| create/use the HID path | ✅ demonstrated, both routes |
| inject mouse movement and buttons | ✅ |
| inject keyboard input | ✅ |
| coexist with the native Android UI | ✅ — the device shows its own UI throughout |
| operate over USB | ✅ both |
| operate over Wi-Fi | ✅ UHID only; AOA cannot |
| no remote-control window | ✅ — no video surface exists at all in these modes |

## 3. Theoretically sound but unverified for *our* design

| item | assessment |
|---|---|
| process lifetime under our own control channel | scrcpy keeps the server alive via the adb connection; if the connection is the lifeline, a dropped link kills the HID device |
| **Android 12+ phantom process killer** | targets children of *app* processes; adb-shell/shell-UID processes appear **not** to be tracked. This is an inference from the mechanism's design, not a documented exemption — must be observed |
| long-idle survival (hours) | untested; a Mode 2 session may sit idle all day |
| behaviour when the HID process is killed mid-session | pointer presumably vanishes; recovery path undefined |

## 4. Requires a physical-device spike

| # | question | why hardware |
|---|---|---|
| S1 | does UHID open on our target devices | OEM policy, per Q-08 — **same matrix, do not duplicate** |
| S2 | does the shell process survive hours idle, screen-off, and Doze | no documentation covers this |
| S3 | does it survive Wi-Fi drop → reconnect, and what must be redone | transport-dependent |
| S4 | **does AOA work on Windows** | scrcpy's FAQ documents *"Could not find any USB device"* on Windows as a known driver problem. **Our platform is Windows.** This is a real risk to the AOA fallback, and it is the one item here that could invalidate O2/O3 |
| S5 | phantom-process behaviour on Android 12+ | inference only, above |

## 5. The smallest spike, if one is run

Do not build anything. The spike is **operating existing binaries and
recording behaviour** — no TabBridge code is written.

```
Setup:  one target device + a Windows PC + stock scrcpy
Run:    scrcpy --no-video --no-audio --keyboard=uhid --mouse=uhid
        scrcpy --otg
Observe against S1-S5.
```

| success criterion | pass |
|---|---|
| C1 a system pointer appears with no APK installed | yes/no per device |
| C2 move, L/R/M click, scroll, drag all work in the native UI | yes/no |
| C3 keyboard types correctly with layouts matched | yes/no |
| C4 session survives 2h idle with screen off | yes/no |
| C5 survives Wi-Fi drop; recovery steps recorded | steps documented |
| C6 `--otg` works on Windows without driver surgery | **yes/no — the key risk** |

Effort: hours, not days. Output is a table of observations appended to Q-08's
matrix, not code.

## 6. Conclusion

| claim | verdict |
|---|---|
| Mode 2 can work with no APK | **confirmed** — demonstrated by scrcpy |
| over Wi-Fi, no APK | **confirmed** — UHID path |
| with no USB debugging at all | **confirmed** — AOA/OTG, USB only |
| on *our* target devices | **unknown** — Q-08 |
| with AOA on *Windows* | **at risk** — documented driver problems, S4 |

Option B in `q09-android-client.md` is therefore viable for Mode 2 on the
evidence. It remains unproven for Mode 1, which is Q-12.
