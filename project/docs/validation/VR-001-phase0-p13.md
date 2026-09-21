---
updated: 2026-09-21
record: VR-001
scope: Phase 0 harness + P1.3 (read-only WCID probe)
host class: W-DIRTY — NOT valid as V1 clean-host evidence
result: P1.3 PASS (descriptors found) · V1 BLOCKED · V2 partially informed
---

# VR-001 — Phase 0 + P1.3

## 1. Environment

| | |
|---|---|
| host | `SRPPC3`, Windows 10 Pro 10.0.19045, x64 |
| host class | **W-DIRTY** — see `2026-09-21-environment.md` |
| why not W-CLEAN | spacedesk installed (incl. its own display driver); Samsung USB package claiming `VID_18D1`; adb + scrcpy present; Windows 10 not 11 |
| harness | `harness/phase0-snapshot.ps1` — read-only, no dependencies |
| evidence | `evidence/E-01` … `E-09` |

**Interpretation rule applied throughout: nothing here is V1 evidence.**

## 2. Hardware used

| | |
|---|---|
| device | Xiaomi Redmi 10 2022, `21121119SG`, codename `selene` |
| Android | 13 (SDK 33), build `TP1A.220624.014`, arm64-v8a |
| serial | `e4813f500601` |
| USB state | normal MTP + ADB composite, `adb devices` = `device` |
| matrix role | **D3** (Xiaomi) |

Not present: D1, D2, D4.

## 3. Windows state at capture

Three function nodes on the attached device:

| node | service | INF section | provider |
|---|---|---|---|
| SAMSUNG Mobile USB Composite Device | `dg_ssudbus` | `ssud.Install.Ext` | SAMSUNG Electronics 2.21.0.0 |
| spacedesk Android USB Device | `spacedeskAndroidUsb` | `spacedeskAndroidUsb_Device.NT` | datronicsoft 1.0.486.13 |
| ADB Interface | **`WINUSB`** | **`WINUSB.NT`** | **Microsoft 10.0.19041.1** |

## 4. Procedure

Read-only only. No accessory-mode switch, no `scrcpy`, no driver/INF/registry/
PnP modification, no new dependency, no libwdi or Zadig.

| step | action |
|---|---|
| 1 | host/OS snapshot → E-01 |
| 2 | full PnP snapshot → E-02 |
| 3 | `VID_18D1` nodes with hardware IDs, compatible IDs, driver binding → E-03 |
| 4 | `pnputil /enum-devices`, `/enum-drivers` → E-04, E-05 |
| 5 | **P1.3a** cached MS OS descriptor result (`usbflags` `osvc`) → E-06 |
| 6 | **P1.3b** WCID compatible-ID search → E-07 |
| 7 | Device Parameters under the USB enum tree → E-08 |
| 8 | SetupAPI log excerpt → E-09 |

Step 6 was run twice: the first pass searched instance IDs only and reported a
false `NOT FOUND`. Corrected to search `DEVPKEY_Device_CompatibleIds`. Both the
error and the correction are recorded in E-07.

## 5. Expected result

Unknown by design. P1.3 asked only whether this device advertises MS OS
descriptors, and whether any WinUSB compatible ID is already honoured.

## 6. Actual result

### P1.3a — MS OS descriptor support: **FOUND**

`HKLM\SYSTEM\CurrentControlSet\Control\usbflags\18D12D010404`:

```
osvc = [0x01 0x01]
```

| field | value | meaning |
|---|---|---|
| cache key | `18D1` `2D01` `0404` | VID, PID, **bcdDevice** |
| `osvc` byte 0 | `0x01` | device **answered** the MS OS descriptor query |
| `osvc` byte 1 | `0x01` | vendor request code `0x01` |

### P1.3b — WinUSB compatible ID: **FOUND**

ADB Interface node, `DEVPKEY_Device_CompatibleIds`:

```
USB\MS_COMP_WINUSB | USB\Class_ff&SubClass_42&Prot_01 | ...
```

bound to `Service = WINUSB`, `InfSection = WINUSB.NT`,
`Provider = Microsoft`.

### P1.3c — extended properties: **FOUND**

`…\VID_18D1&PID_2D01&ADB\…\Device Parameters`:

```
ExtPropDescSemaphore = 1
DeviceInterfaceGUID  = {F72FE0D4-CBCB-407D-8814-9ED673D0DD6B}
```

The device supplies its own device-interface GUID through the MS OS extended
properties descriptor.

### Descriptor summary

| question asked | answer |
|---|---|
| descriptor / version | MS OS descriptor **1.0** (vendor code `0x01`), with both the *compatible ID* and *extended properties* feature descriptors |
| compatible ID | `WINUSB`, on the ADB function |
| interface association | interface `MI_01` (ADB, `Class_ff SubClass_42 Prot_01`). Interface `MI_00` reports `MTP` instead |
| does it imply automatic WinUSB binding | **Yes, demonstrated** — in-box `winusb.inf` is bound, provider Microsoft, no third-party INF |
| does it remove the need for our signed INF | **No — it changes the question.** Proven for the *ADB* interface in *normal* mode. Whether the *accessory* interface advertises `MS_COMP_WINUSB` is untested and cannot be read without a mode switch |

## 7. Evidence

| file | contents |
|---|---|
| `E-01-host.txt` | OS identity |
| `E-02-pnp-all.txt` | full PnP snapshot, 239 lines |
| `E-03-target-vid-nodes.txt` | `VID_18D1` nodes, IDs, driver binding |
| `E-04-pnputil-devices.txt` | `pnputil /enum-devices /connected`, 1830 lines |
| `E-05-pnputil-drivers.txt` | `pnputil /enum-drivers`, 815 lines |
| `E-06-msos-usbflags.txt` | `usbflags` cache, 15 `18D1*` entries |
| `E-07-wcid-compatible-ids.txt` | corrected WCID search |
| `E-08-device-parameters.txt` | Device Parameters incl. `DeviceInterfaceGUID` |
| `E-09-setupapi-excerpt.txt` | SetupAPI lines matching `VID_18D1` |

## 8. Status

| id | item | status |
|---|---|---|
| P0 | harness + evidence capture | **PASS** |
| P1.3 | read-only WCID probe | **PASS** — descriptors found and characterised |
| V1 | stock `--otg` on clean Windows | **BLOCKED** — no W-CLEAN host |
| V2a | WinUSB binds in accessory mode | **NOT TESTABLE** read-only; needs mode switch |
| V2b | INF installs without test-signing under EV cert | **BLOCKED** — no EV certificate (ADR D-01 requirement, not yet procured) |
| V3–V6 | coexistence, replug, reboot, two devices | not attempted |
| O2 | `PID_2D01` accessory-range question | **UNRESOLVED — by instruction** |

### On O2, precisely

Read-only evidence shows `PID_2D01` in use **while in normal MTP+ADB mode**
(`MS_COMP_MTP` on `MI_00`, ADB on `MI_01`, `adb devices` = `device`). The AOA
specification assigns `0x2D00`–`0x2D05` to accessory mode. **No conclusion is
drawn.** Whether this device reuses `2D01` in accessory mode, and whether that
constitutes a collision, is answerable only by V2.

One datum recorded without interpretation: the `MI_00` node's
`BusReportedDeviceDesc` reads `Android Accessory Interface`, while its
compatible ID is `MS_COMP_MTP`.

## 9. Root cause — none required

No failures. The one defect was in the harness (E-07's first pass), found,
corrected, and both states retained.

## 10. Impact on architecture

**None yet. No ADR change is warranted on this evidence.**

| finding | effect on D-07 / the signed-INF plan |
|---|---|
| this device answers MS OS descriptor queries | raises a concrete, testable possibility that accessory mode also advertises `MS_COMP_WINUSB`, which would need **no INF and no signing** |
| in-box WinUSB binding via WCID is demonstrated here | the mechanism our fallback would rely on is real and in use on this host |
| but only for the ADB interface, in normal mode | Android's AOA implementation is **not** known to advertise WinUSB compatible IDs for the accessory interface. The plan stands unchanged until V2 |
| `osvc` is cached per VID+PID+**bcdDevice** | if accessory mode changes `bcdDevice`, Windows performs a **fresh** MS OS query — so normal-mode caching does not predetermine the accessory-mode result |

The signed WinUSB INF therefore remains the planned mechanism (ADR D-01, C1).
If V2 shows the accessory interface is WCID-enabled, the INF becomes a
fallback for non-WCID devices rather than the primary path — a simplification,
not an architecture change.

## 11. Follow-up

| # | action | needs |
|---|---|---|
| F1 | V2a — switch to accessory mode, re-read `usbflags`/compatible IDs | **physical**: consent to mode-switch the phone |
| F2 | V1 — stock `--otg` | **physical**: a clean Windows 11 host |
| F3 | V2b — production signing | EV certificate procurement (ADR D-01) |
| F4 | Repeat P1.3 per device | D1/D2/D4 hardware |

### Incidental finding

`E-08` shows a **Pixel 8 Pro** (`VID_18D1&PID_4EE1\45281FDJG000SX`, Label
"Pixel 8 Pro") in this host's USB enumeration history — not currently
attached. If that device is available to the project it satisfies **D1**, the
AOSP baseline the matrix lacks. Recorded as an observation; availability
unconfirmed.
