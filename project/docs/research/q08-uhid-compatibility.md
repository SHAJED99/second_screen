---
updated: 2026-09-21
status: analysis
question: Q-08
---

# Q-08 — UHID compatibility

No compatibility floor is declared here. The evidence says a clean
version-based floor may not exist.

## 1. Confirmed by documentation / source

| fact | evidence |
|---|---|
| UHID needs **no root** | scrcpy runs it as shell UID |
| UHID needs **no `INJECT_EVENTS`** | it creates a kernel HID device; the input arrives as hardware |
| UHID needs **ADB / shell UID** to start | the process opening `/dev/uhid` must be in the `shell` domain |
| AOSP grants shell that access | `private/shell.te`: `allow shell uhid_device:chr_file rw_file_perms;` |
| That rule is old | added in an AOSP merge dated **2017-05-27**, commented "shell input injection" — i.e. the Oreo development cycle, not a recent addition |
| Android renders a **real system pointer** | the device is a HID mouse; indistinguishable from a plugged-in mouse |
| Works over **USB and Wi-Fi** | UHID is local to the device; the transport only carries our commands |
| Cable never required (Android 11+) | Wireless debugging pairs on-device with a pairing code |
| Keyboard layout is **not** automatic | HID sends scancodes; the device's layout must be configured once to match the PC |
| Virtual-display pointer needs Android 15+ | `ASSOCIATE_INPUT_DEVICE_TO_DISPLAY`; relevant only if we attach a pointer to a *virtual* display |
| ARM64 is irrelevant to UHID | it is a kernel interface, not native code we ship; scrcpy's server is Java via `app_process` |

## 2. Contradicted in the field — the important finding

The AOSP rule dates from 2017, yet **scrcpy users hit
`open failed: EACCES` on real devices**, e.g. a Huawei P9 Plus on
Android 8.0.0. scrcpy's own docs decline to name a version, saying only that
UHID "may not work on old Android versions due to permission errors".

**Conclusion: the constraint is OEM SELinux policy, not Android version.** An
OEM can ship an Android 14 build with the rule stripped, or an Android 9 build
with it intact. Any single number we write into the SRS would be a fiction.

Related OEM divergence already documented:

| OEM | observed restriction |
|---|---|
| Xiaomi / MIUI | requires the separate **"USB debugging (Security Settings)"** toggle |
| Huawei | UHID open denied on at least one Android 8 build |
| Samsung (Knox) | untested here; Knox policy is known to restrict debug surfaces |

## 3. Uncertain — resolvable only on hardware

| question | why it can't be answered from docs |
|---|---|
| the practical version floor | it is per-build, not per-version |
| how common stripped policy is in 2026 devices | no public dataset |
| Samsung tablet behaviour | the single most important case — Samsung dominates Android tablets — and untested |
| behaviour after device reboot | `adb tcpip` state and port change on reboot; wireless-debugging pairing persists but the port does not |
| behaviour after Wi-Fi reconnect / IP change | mDNS discovery may cover it; unverified |
| whether the HID device survives screen-off/lock | unverified |
| right-click and middle-click mapping across OEM launchers | Android honours HID buttons, but per-OEM behaviour varies |
| scroll granularity and direction | HID wheel semantics vs OEM settings |

## 4. Capability — what UHID gives once it opens

| capability | expectation | confidence |
|---|---|---|
| real system pointer | yes | high — it is a HID mouse |
| mouse movement (relative) | yes | high |
| left / right / middle click | yes | high; per-app right-click semantics vary |
| scroll | yes | high |
| drag | yes | high |
| keyboard text | yes, full | high |
| modifier keys | yes | high |
| correct characters | **only if layouts match** | high — documented, needs one-time setup |
| background operation | yes, while the shell process lives | medium |

## 5. Smallest hardware test matrix

Four devices, chosen to separate *version* from *OEM policy* — the whole point
of section 2. Anything less cannot distinguish the two.

| # | device class | purpose |
|---|---|---|
| D1 | Pixel or AOSP-close, current Android | baseline: proves our code, not the device |
| D2 | **Samsung tablet**, current Android | the primary target form factor; Knox is the risk |
| D3 | Xiaomi/Redmi, current Android | confirms the "Security Settings" toggle path |
| D4 | Any device, **Android 10 or 11** | probes the low end of the version range |

Add D5 (Huawei or another non-GMS OEM) only if that market is in scope.

### Per-device checklist

| step | pass criterion |
|---|---|
| T1 open `/dev/uhid` as shell | no `EACCES` |
| T2 pointer appears | visible system cursor, not an app overlay |
| T3 move / left / right / middle / scroll / drag | all behave as a physical mouse |
| T4 keyboard: ASCII, modifiers, non-ASCII | correct characters with layouts matched |
| T5 after device reboot | reconnect path works; document the manual steps |
| T6 after Wi-Fi drop and IP change | reconnects or fails cleanly |
| T7 after screen lock / unlock | HID device survives |
| T8 over USB and over Wi-Fi | both transports |
| T9 with mirroring active | no conflict with Mode 1 |

Two transports × nine checks × four devices is the minimum honest sweep.

## 6. What this means for Q-07

O1 (UHID only) carries an unbounded compatibility risk that no amount of
reading will bound. O3 (UHID + AOA) degrades to a cable on any device whose
OEM stripped the policy — which makes **AOA the compatibility floor**, not a
convenience. That is an argument for O3 that did not exist before this
analysis, but the test matrix must run before it is decided.
