---
updated: 2026-09-21
status: setup only — no tests executed
scope: environment inventory ahead of the AOA V1/V2 sweep
---

# Validation environment — inventory

Captured before any test ran. No product code, no test execution.

## 1. Windows host available now

| property | value |
|---|---|
| OS | **Windows 10 Pro, 10.0.19045**, 64-bit |
| role per `validation-plan.md` | **W-DEV** — and heavily contaminated |
| qualifies as W-CLEAN | **No** |

### Why it cannot serve as W-CLEAN

| # | contaminant | evidence |
|---|---|---|
| E1 | **spacedesk fully installed** — a direct competitor occupying Mode 1's exact niche | `spacedesk Graphics Adapter` (Display), `spacedesk virtual Bus` (System), `spacedesk Android Control` (System), `spacedesk Android USB Device` (USBDevice) |
| E2 | **Samsung USB driver package present and claiming the device** | composite node bound to `dg_ssudbus`, INF section `ssud.Install.Ext`, provider "SAMSUNG Electronics Co., Ltd." — **on a Xiaomi phone** |
| E3 | Android SDK platform-tools installed | `adb` 1.0.41 / 36.0.0-13206524 |
| E4 | scrcpy installed | 3.3.4, via WinGet |
| E5 | OS is Windows 10, plan specifies Windows 11 | see above |

E1 and E2 are not incidental. E2 is a live instance of the **W4 failure mode
predicted in `q13-aoa-on-windows.md`** — a vendor USB package claiming
`VID_18D1` generically, regardless of the actual manufacturer.

## 2. Android device available now

| property | value |
|---|---|
| manufacturer | Xiaomi |
| model | `21121119SG` (Redmi 10 2022, codename `selene`) |
| Android | **13** (SDK 33) |
| build | `TP1A.220624.014` |
| ABI | `arm64-v8a` |
| adb state | `device` — already authorised |
| serial | `e4813f500601` |

Maps to **D3** in the plan's matrix (the Xiaomi case, which exists to confirm
the "USB debugging (Security Settings)" path).

**D1 (Pixel/AOSP), D2 (Samsung tablet), D4 (Android 10/11) are not present.**

## 3. Current USB driver bindings

The device presently enumerates as `VID_18D1&PID_2D01` with three claimed
function nodes:

| node | service | INF section | provider |
|---|---|---|---|
| SAMSUNG Mobile USB Composite Device | `dg_ssudbus` | `ssud.Install.Ext` | SAMSUNG Electronics |
| spacedesk Android USB Device (`&MS_COMP_MTP&REDMI_10_2022`) | `spacedeskAndroidUsb` | `spacedeskAndroidUsb_Device.NT` | datronicsoft |
| ADB Interface (`&ADB`) | `WINUSB` | `WINUSB.NT` | **Microsoft** |

Two observations, recorded as facts rather than conclusions:

| # | observation | relevance |
|---|---|---|
| O1 | the ADB function is already bound to **Microsoft's WinUSB** | the WinUSB binding mechanism our AOA plan depends on is demonstrably in use on this host for a different function |
| O2 | the device reports `PID_2D01` **while in normal MTP+ADB mode** (`adb devices` lists it as `device`, not in accessory mode) | `0x2D00`–`0x2D05` is the documented Google **accessory** PID range. If a device's normal-mode PID collides with the accessory range, "bind WinUSB to the accessory PID" becomes ambiguous. **To be confirmed during V2** — not asserted here |

O2 matters for V2's design and was not anticipated in `q13-aoa-on-windows.md`.
It is an observation about this device, not a general claim.

## 4. Consequences for the sweep

| item | status |
|---|---|
| V1 (stock `scrcpy --otg` on clean Windows) | **BLOCKED** — no W-CLEAN host exists |
| V2 (WinUSB binding) | partially runnable here; production-signing half blocked (no EV certificate yet — ADR D-01) |
| V3 (ADB + AOA coexistence) | runnable here, on a contaminated host |
| V4 (unplug/replug ×10) | needs physical cable access |
| V5 (after Android reboot) | needs physical device access |
| V6 (two devices) | **BLOCKED** — only one device present |
| G1 UHID (T1–T9) | runnable on D3 only |
| G3 Mode 1 renderer (U1–U5) | **not applicable** — ADR D-06 struck R3 as primary |

No tests have been run. Awaiting approval of the test plan.
