---
updated: 2026-09-21
status: ready to run — blocked on D-02 (device scope)
covers: Q-08 T1-T9 · Q-10 S1-S5/C1-C6 · Q-12 U1-U5 · Q-13 V1-V6
---

# Hardware validation plan

One sweep. Every open technical item in the research is answerable in a single
session per device — they were deliberately merged rather than run as four
spikes.

**No performance targets appear here.** This plan produces measurements; the
targets get written afterwards, into the SRS, from what is measured.

## Required devices

Device *count* is fixed by the need to separate Android version from OEM
policy. Device *identity* is blocked on **D-02**.

| # | role | why this one |
|---|---|---|
| D1 | Pixel / AOSP-close, current Android | baseline — proves our method, not the device |
| D2 | Samsung tablet, current Android | primary target form factor; Knox is the largest untested risk |
| D3 | Xiaomi / Redmi, current Android | confirms the "USB debugging (Security Settings)" path |
| D4 | any device on Android 10 or 11 | probes the low end |
| D5 | Huawei or other non-GMS | **only if that market is in scope** — D-02 |

If only one device is available, the output is "verified on one device", not a
support claim. That is a different plan, not a smaller one.

## Required Windows environment

| # | environment | purpose |
|---|---|---|
| W-CLEAN | Windows 11, freshly imaged, **no Android drivers, no Zadig, no adb** | the only environment that answers Q-13 V1 honestly |
| W-DEV | ordinary development machine | everything else |

W-CLEAN is not optional. A machine that has ever had Zadig or a vendor USB
package on it cannot tell us what a user's machine will do.

## Tooling

Stock binaries only — **no TabBridge code is written for this sweep**.
`adb`, `scrcpy`, and Windows Device Manager.

## Test groups

### G1 — UHID availability and capability (Q-08 T1–T9)

| # | test | expected observation | pass |
|---|---|---|---|
| T1 | open `/dev/uhid` as shell | opens, or `EACCES` | no `EACCES` |
| T2 | pointer appears | a system cursor, not an app overlay | visible |
| T3 | move · L/R/M click · scroll · drag | behaves as a physical mouse in the native UI | all four |
| T4 | keyboard: ASCII, modifiers, non-ASCII | correct characters with layouts matched | correct |
| T5 | after device reboot | reconnect path works | steps recorded |
| T6 | after Wi-Fi drop and IP change | reconnects, or fails cleanly | no hang |
| T7 | after screen lock/unlock | HID device survives | survives |
| T8 | over USB and over Wi-Fi | both transports | both |
| T9 | with mirroring active | no conflict with Mode 1 | no conflict |

### G2 — headless Mode 2 durability (Q-10 S1–S5, C1–C6)

| # | test | expected observation | pass |
|---|---|---|---|
| S2/C4 | 2h idle, screen off, Doze | session alive | pointer still works |
| S3/C5 | Wi-Fi drop → reconnect | recovery steps enumerated | documented |
| S5 | Android 12+ phantom-process behaviour | shell process not killed | survives |
| C1 | system pointer with **no APK installed** | confirmed per device | yes |
| C6 | `scrcpy --otg` on **W-CLEAN** | works, or reproduces W1 | recorded either way |

C1 is a re-confirmation on our devices of what scrcpy already demonstrates;
C6 is genuinely new information and belongs to G4.

### G3 — Mode 1 headless renderer (Q-12 U1–U5)

Runs **only if D-06 = no**. If an ADB-installed APK is permitted, R2 is proven
and this group is skipped entirely.

| # | test | expected observation | pass |
|---|---|---|---|
| U1 | fullscreen layer Z-order vs launcher, keyguard, system UI | layer stays on top | on top |
| U2 | rotation and screen-off/on | layer survives | survives |
| U3 | device's own window transitions | no teardown | stable |
| U4 | secure/HDCP layer interaction | documented behaviour | no crash |
| U5 | same result across D1–D4 | **OEM compositor divergence** | consistent |

U5 is the decisive one: if R3 works on D1 and fails on D2, R3 buys nothing.

### G4 — AOA on Windows (Q-13 V1–V6)

| # | test | expected observation | pass |
|---|---|---|---|
| V1 | stock `scrcpy --otg` on **W-CLEAN** | works, or fails exactly as W1 | outcome recorded |
| V2 | after binding WinUSB to the accessory VID/PID | reliably detected | detected |
| V3 | ADB and AOA on one device together | both usable, or conflict documented | documented |
| V4 | unplug/replug ×10 | binding survives every time | 10/10 |
| V5 | after Android reboot | accessory mode re-triggers, no user action | automatic |
| V6 | two devices attached | disambiguated by serial | correct |

V1 + V2 together decide whether AOA is a shippable fallback or a developer
trick — i.e. whether **D-07 = both** is buildable.

## Measurements to capture

Recorded as numbers, not judged against any target.

| # | measurement | unit | why |
|---|---|---|---|
| M1 | Mode 2 input latency, USB | ms | the figure that decides whether Mode 2 feels seamless |
| M2 | Mode 2 input latency, Wi-Fi | ms | as above |
| M3 | input latency **jitter** (p50/p95/p99) | ms | jitter governs pointer feel more than the mean |
| M4 | UHID session setup time | ms | onboarding feel |
| M5 | reconnect time after Wi-Fi drop | s | BRD §16 |
| M6 | max resolution the device HW-decodes | px | bounds the Mode 1 dropdown |
| M7 | sustained frame rate at that resolution | fps | Mode 1 usability |
| M8 | Mode 1 glass-to-glass latency | ms | Mode 1 usability |
| M9 | bandwidth, static desktop vs scrolling text | Mbps | transport sizing, Q-03 |

M1–M3 and M8 are the numbers the SRS is currently missing. Until they exist,
the SRS's non-functional rows stay empty.

## Outputs

| output | goes to |
|---|---|
| per-device G1–G4 results | `research/q08-uhid-compatibility.md` §5 |
| M1–M9 | `project/docs/SRS.md` non-functional section |
| AOA verdict | ADR D-07 |
| R3 verdict | ADR D-06 |

## Exit criteria

The sweep is complete when every device in scope has a G1 row, G4 has run on
W-CLEAN, and M1–M9 exist for at least one device per transport. At that point
D-04, D-05, D-06 and D-07 become answerable on evidence.
