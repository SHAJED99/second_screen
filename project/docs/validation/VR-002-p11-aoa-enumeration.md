---
updated: 2026-09-21
record: VR-002
scope: P1.1 — AOA accessory-mode enumeration capture
host class: W-DIRTY — NOT valid as V1 clean-host evidence
result: P1.1 PARTIAL — O2 RESOLVED · WCID question ANSWERED · takeover BLOCKED by a third party
---

# VR-002 — P1.1 AOA enumeration

## 1. Environment

Unchanged from VR-001. `SRPPC3`, Windows 10 Pro 10.0.19045, **W-DIRTY**
(spacedesk installed, Samsung USB package present, adb + scrcpy present).

Also running at test time: `spacedeskService`, `spacedeskServiceTray`,
`scrcpy_tray`.

## 2. Hardware

Xiaomi Redmi 10 2022 (`21121119SG`, `selene`), Android 13 / SDK 33,
serial `e4813f500601`. Matrix role **D3**.

## 3. Procedure

`scrcpy --otg` was forbidden, so the harness
(`harness/p11-aoa-trigger.ps1`) issues the AOA vendor control requests on EP0
itself, through the **in-box Microsoft WinUSB stack** reached by P/Invoke
(`setupapi.dll` + `winusb.dll`). No libusb, no libwdi, no Zadig, no INF, no
registry write, no driver change.

| step | action |
|---|---|
| 1 | pre-switch capture → `evidence/p11-pre/` |
| 2 | release the ADB WinUSB interface (`adb kill-server`; a stray `adb.exe` also had to be stopped) |
| 3 | open `{F72FE0D4-CBCB-407D-8814-9ED673D0DD6B}`, `WinUsb_Initialize` |
| 4 | AOA `GET_PROTOCOL` (`0xC0`, req 51) |
| 5 | AOA `SEND_STRING` ×4 (`0x40`, req 52), then `ACCESSORY_START` (`0x40`, req 53) |
| 6 | wait 6 s, post-switch capture → `evidence/p11-post/` |
| 7 | Android-side state via `adb shell dumpsys usb` |

Two harness defects were found and fixed before the run: a duplicate
`-UsingNamespace`, and `[ushort]`/`0xC0000000` not being valid PowerShell 5.1
literals. Recorded for reproducibility.

## 4. Expected result

The device re-enumerates with an accessory-range PID; the accessory interface
is inspected for `MS_COMP_WINUSB`.

## 5. Actual result

### 5.1 AOA is supported, at version 2

```
AOA_PROTOCOL_VERSION: 2  (bytes: 2,0; transferred=2)
```

**AOAv2 — the version that carries HID.** Confirmed on D3 by direct control
transfer, not from specification.

### 5.2 All AOA requests succeeded — and nothing re-enumerated

```
SEND_STRING[0] ok=True transferred=21
SEND_STRING[1] ok=True transferred=25
SEND_STRING[2] ok=True transferred=31
SEND_STRING[3] ok=True transferred=6
ACCESSORY_START ok=True win32=0
```

Post-capture diff of all `VID_18D1` nodes and their driver bindings:

```
NO DIFFERENCE in VID_18D1 nodes or driver bindings
```

No new PID in the enum tree (`VID_18D1&PID_2D0*` → only `2D01`), no new
`usbflags` entry (only `18D12D010404`), no new SetupAPI activity.

### 5.3 Why — the device was already in accessory mode, owned by spacedesk

`adb shell dumpsys usb`:

```
current_functions=ACCESSORY
current_functions_applied=true
current_accessory={
  manufacturer=datronicsoft
  model=spacedesk
  description=datronicsoft
  version=1.0
  uri=https://play.google.com/store/apps/details?id=ph.spacedesk.beta
  serial=1234
}
```

Corroborated by the **pre-switch** capture, taken before any request was sent:

```
InstanceId  : USB\VID_18D1&PID_2D01&MS_COMP_MTP&REDMI_10_2022\...\0000
BusReportedDeviceDesc = Android Accessory Interface
```

The interface was already named *Android Accessory Interface* at capture time.

### 5.4 Enumeration as it actually stands

| property | value |
|---|---|
| VID | `0x18D1` (Google) |
| PID | `0x2D01` — AOA **accessory + ADB** |
| bcdDevice | `0x0404` (from `REV_0404`) |
| interfaces | `MI_00` accessory, `MI_01` ADB |
| `MI_00` compatible IDs | `USB\MS_COMP_MTP`, `TS_USB\MS_COMP_MTP`, `USB\Class_ff&SubClass_ff&Prot_00` |
| `MI_00` binding | `spacedeskAndroidUsb` / `spacedeskAndroidUsb_Device.NT` / datronicsoft |
| `MI_01` compatible IDs | **`USB\MS_COMP_WINUSB`**, `USB\Class_ff&SubClass_42&Prot_01` |
| `MI_01` binding | `WINUSB` / `WINUSB.NT` / **Microsoft** |
| MS OS descriptor | supported, v1.0, vendor code `0x01` (`osvc = [0x01 0x01]`) |

## 6. Evidence

| path | contents |
|---|---|
| `evidence/p11-pre/E-01…E-09` | full pre-switch state |
| `evidence/p11-post/E-01…E-09` | full post-switch state |
| `harness/p11-aoa-trigger.ps1` | the trigger, reproducible |

## 7. Status

| id | item | status |
|---|---|---|
| P1.1a | pre-switch capture | **PASS** |
| P1.1b | AOA protocol probe | **PASS** — AOAv2 |
| P1.1c | observe re-enumeration | **NOT TESTABLE on this host** — device already in accessory mode; nothing to observe |
| P1.1d | accessory interface WCID check | **PASS** — answered, see §8 |
| P1.1e | driver/service/INF binding | **PASS** |
| O2 | `PID_2D01` ambiguity | **RESOLVED** |

## 8. Findings

### F1 — O2 is resolved, and the earlier reading was wrong

`PID_2D01` is **not** a collision between a normal-mode PID and the accessory
range. It **is** the accessory+ADB PID, used exactly as the AOA specification
assigns it. The device has been in accessory mode throughout.

VR-001 described this device as being in "normal MTP + ADB mode". That was
wrong. The `MS_COMP_MTP` compatible ID on `MI_00` is misleading: the interface
is an accessory interface that *reports* an MTP compatible ID.

### F2 — the accessory interface does **not** advertise WinUSB

The P1.3 hope is answered, negatively, for this device:

| interface | compatible ID | auto-bound driver |
|---|---|---|
| `MI_01` ADB | `MS_COMP_WINUSB` | in-box Microsoft WinUSB |
| `MI_00` **accessory** | `MS_COMP_MTP` | a third-party INF (spacedesk's) |

WCID gives WinUSB for free on the **ADB** interface only. The accessory
interface reports MTP and would not auto-bind WinUSB. **Our signed WinUSB INF
remains necessary** — this evidence supports the existing plan rather than
displacing it.

### F3 — AOA accessory ownership is exclusive, and a competitor held it

Every AOA request returned success, yet Android kept `current_accessory` =
spacedesk. The accessory session is single-owner and was not transferred.

This is a **contention risk not previously identified**: any installed app
holding an AOA accessory session — a competitor, or a leftover — can prevent
TabBridge's AOA fallback from acquiring the device. It is a real product risk,
and it was found by accident on a normal user machine.

## 9. Root cause

| observation | cause |
|---|---|
| no re-enumeration | device already in accessory+ADB mode; `ACCESSORY_START` was effectively a no-op |
| our strings ignored | Android retained spacedesk's accessory registration |
| initial `OPEN_FAILED win32=5` | `adb.exe` held the WinUSB interface exclusively; resolved by stopping it |

## 10. Impact on architecture

**No ADR change is warranted.** The evidence confirms the existing plan:

| finding | effect |
|---|---|
| AOAv2 confirmed on D3 | D-07's AOA half is viable on this device |
| accessory interface is not WCID/WinUSB | the signed WinUSB INF stays the primary mechanism (ADR C1) |
| accessory ownership is exclusive | a **new operational constraint**, not an architecture change: TabBridge must detect an existing accessory owner and report it, which the ADR §5 contract already accommodates via `aoa: UNSUPPORTED`/`NO_HOST_DRIVER` plus the D-05 "state the reason" rule |

F3 may deserve a distinct capability value (e.g. `aoa: OWNED_BY_OTHER`) when
the connection manager is specified. Not changing the ADR on one device's
evidence.

## 11. Recovery and final state

No recovery was needed. Nothing persistent was modified.

| item | state |
|---|---|
| device | `adb devices` = `device`; healthy |
| accessory session | still spacedesk's, as found |
| PnP nodes and bindings | byte-identical pre vs post |
| adb server | stopped during the test, restarted after |
| drivers / INFs / registry | untouched |

## 12. Follow-up

| # | action | needs |
|---|---|---|
| F1 | re-run P1.1 with spacedesk's service stopped, to observe a genuine mode transition and a real accessory-mode enumeration | consent to stop spacedesk |
| F2 | repeat on a device with no competing accessory app | D1/D2/D4 hardware |
| F3 | V1/V2 on a clean Windows 11 host | still BLOCKED |
