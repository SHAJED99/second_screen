---
updated: 2026-09-22
status: observation only - nothing was changed on the host
scope: pre-change snapshot of the daily Windows installation (W-DEV), for rollback reference
raw: current-host-baseline-20260922-1923/ (00-16)
---

# Host baseline - SRPPC3, 2026-09-22 19:23

Captured read-only before any D-09 change. **This is evidence, not a backup:**
it records what the machine looked like; it cannot put anything back. The
numbered files beside this document hold the full output; this page is the
summary and the index.

| file | contents |
|---|---|
| `00-capture-script.ps1` | the script that produced every other file |
| `01-system.txt` | OS, boot mode, Secure Boot, VBS, uptime |
| `02-hardware.txt` | CPU, RAM, board, BIOS, memory modules, USB |
| `03-gpu-display.txt` | GPUs, DXGI LUIDs, display paths, monitors, GPU pinning |
| `04-drivers-relevant.txt` | display/USB/virtual driver packages, bindings, filters, UMDF binaries |
| `05-drivers-all-pnputil.txt` | every driver-store package |
| `06-drivers-loaded.txt` | `driverquery /v` - loaded kernel drivers |
| `07-services.txt` | every service, plus binaries for the relevant ones |
| `08-devices.txt` | every device, present and hidden, with problem codes |
| `09-registry.txt` | the D-09-relevant keys, each with a note on what it is |
| `10-boot.txt` | `bcdedit` attempt (see the gaps section) |
| `11-processes-sessions.txt` | sessions, remote control, capture, GPU activity, Defender, Update |
| `12-software.txt` | installed programs and tool versions |
| `13-network.txt` | adapters, addresses, listening ports, firewall profile state |
| `14-storage.txt` | disks, partitions, volumes, unallocated space, BitLocker |
| `15-checksums.txt` | SHA-256 of the D-09 project files and the media |
| `16-project-state.txt` | git branch, HEAD, status, branches |

## 1. System

| item | value |
|---|---|
| hostname | `SRPPC3` |
| edition | Windows 10 Pro 22H2 (Professional), en-GB |
| build | **19045.6466** |
| architecture | x64 (AMD64) |
| installed | 2024-11-26 |
| uptime at capture | 5 h 17 m (booted 2026-09-22 14:08) |
| boot mode | **UEFI** |
| Secure Boot | **ON** (`UEFISecureBootEnabled = 1`) |
| TESTSIGNING | **OFF** - start options are `NOEXECUTE=OPTIN HYPERVISORLAUNCHTYPE=AUTO NOVGA` only |
| VBS | running (status 2); **Memory Integrity off** (no security services running) |
| hypervisor | present (Hyper-V, WSL, Docker) |
| IddCx | **1.5 (0x1500)** for this build; `IddCx.dll` 10.0.19041.1 |

## 2. Hardware

| item | value |
|---|---|
| board | MSI MS-7E07, BIOS American Megatrends **1.F0** |
| CPU | 13th Gen Intel Core i5-13600K |
| RAM | 32 GB |
| GPU 1 | **Intel Arc A770**, driver **32.0.101.8737** (2026-04-29), `oem14.inf`, `PCI\VEN_8086&DEV_56A0&SUBSYS_15131EF7&REV_08`, status OK, **LUID `0x00000000_0x0000f101`**, vendor `0x8086` device `0x56a0`, flags `0x0` |
| GPU 2 | **Intel UHD 770**, driver **32.0.101.7088** (2026-06-17), `oem11.inf`, `PCI\VEN_8086&DEV_A780&SUBSYS_7E071462&REV_04`, status OK, **LUID `0x00000000_0x0000f513`**, vendor `0x8086` device `0xa780`, flags `0x0` |
| GPU 3 | **Microsoft Basic Render Driver** (software), **LUID `0x00000000_0x0000f4d4`**, vendor `0x1414` device `0x008c`, **flags `0x2`** |
| monitor | **BenQ GW2283** (BNQ, serial N6N01311019, 2022), `DISPLAY\BNQ78E9` |
| active display paths | **exactly 1**: BenQ GW2283, 1920x1080 @ 60.000 Hz, output technology 5 (HDMI), on the Arc |
| USB | one Intel USB 3.20 eXtensible Host Controller, one root hub, two generic hubs; D3 (`VID_18D1&PID_2D01`) attached with composite, spacedesk and ADB function nodes |

## 3-4. Drivers and driver store

Full packages in `05-drivers-all-pnputil.txt`; the display-relevant ones:

| published | original INF | provider | version / date | state |
|---|---|---|---|---|
| `oem14.inf` | `iigd_dch_d.inf` | Intel | 32.0.101.8737, 2026-04-29 | **active** - Arc A770 |
| `oem11.inf` | `iigd_dch.inf` | Intel | 32.0.101.7088, 2026-06-17 | **active** - UHD 770 |
| `oem96.inf` | `spacedeskdisplay.inf` | datronicsoft | 10.2.398.176, 2025-06-02 | installed; device **phantom** at capture |
| `oem57.inf` | `tvvirtualmonitordriver.inf` | TeamViewer | 11.24.54.284, 2024-01-25 | installed; **no device present** |
| `oem99/95/94/83/84/97/98` | spacedesk bus, HID, mouse, Android control, Android USB, audio, video capture | datronicsoft | 2024-2026 | installed; bus and Android control devices present |
| `oem16.inf` | `ssudbus.inf` | Samsung | 2.21.0.0 | installed; bound to D3's composite node |
| `oem43/50/54/56/92` | `android_winusb.inf` | OPLUS, Google, LeMobile | 2014-2016 | installed |
| `oem72.inf` | `arduino_gemma.inf` | libusb-win32 | 1.0.0.0 | installed |

- **Display-class filter drivers: none.** Neither the class key nor any adapter subkey has `UpperFilters` or `LowerFilters`.
- UMDF binaries on disk: `IddCx.dll` 10.0.19041.1, `RdpIdd.dll` 10.0.19041.5794, `spacedeskDisplayUmode1_4.dll` 10.2.398.176, `spacedeskDriverHid.dll`.

## 5. Services (full list in `07-services.txt`)

| service | state | note |
|---|---|---|
| `chromoting` | **Running**, Automatic | **Chrome Remote Desktop**, `remoting_host.exe` 154.0.8037.40 |
| `spacedeskService` | Running, Automatic | can instantiate its display adapter |
| `TeamViewer` | Running, Automatic | virtual monitor driver staged |
| `IntelGraphicsSoftwareService` | Running, Automatic | Intel Graphics Software |
| `TermService`, `UmRdpService`, `SessionEnv` | Running, Manual | RDP stack; no remote session |
| `WinDefend` | Running, Automatic | platform 4.18.26080.4 |
| `wuauserv` / `UsoSvc` | Running (Manual) / Running (Auto) | Windows Update |
| `vmms`, `vmcompute`, `WSLService` | Running | Hyper-V, WSL |
| `com.docker.service`, `VBoxSDS` | Stopped, Manual | Docker, VirtualBox |

## 6. Devices

Display and monitor devices (full inventory, present and hidden, in `08-devices.txt`):

| status | present | class | device | problem |
|---|---|---|---|---|
| OK | yes | Display | Intel Arc A770 | CM_PROB_NONE |
| OK | yes | Display | Intel UHD 770 | CM_PROB_NONE |
| Unknown | **no** | Display | **spacedesk Graphics Adapter** (`SWD\{1BAAD4AC-...}\0000`) | **CM_PROB_PHANTOM** |
| OK | yes | Monitor | Generic PnP Monitor (`DISPLAY\BNQ78E9\7&3A236007&B&UID41010`) | CM_PROB_NONE |
| Unknown | no | Monitor | Generic Non-PnP Monitor | CM_PROB_PHANTOM |

**Recorded because it matters:** the spacedesk adapter was *present* earlier in
this same session and is *phantom* now. It appears and disappears at runtime.
No TeamViewer monitor device exists at capture time.

## 7. Registry (keys and why, values in `09-registry.txt`)

| key | why it is here |
|---|---|
| `...\Control\SecureBoot\State` | Secure Boot as Windows sees it - `1` now |
| `...\Control` -> `SystemStartOptions` | shows TESTSIGNING/DEBUG when set - neither is set now |
| `...\Control\CI\Policy`, `...\Control\DeviceGuard` | code-integrity and VBS configuration |
| `...\Control\GraphicsDrivers` | `TdrLevel 3`, `TdrDelay 8`, `TdrDebugMode 3`, `PlatformSupportMiracast 1`; no `HwSchMode` value |
| `...\GraphicsDrivers\Configuration` | saved display topologies - a new virtual display adds entries |
| `...\Class\{4d36e968-...}` | one subkey per installed display driver; the baseline set is captured |
| `HKLM\SOFTWARE\Microsoft\Windows\Dwm` | compositor settings |
| `HKCU\...\DirectX\UserGpuPreferences` | per-app GPU pinning (W-4): only BlueStacks entries, both `GpuPreference=2` |
| `...\Windows Kits\Installed Roots` | SDK/WDK state (B-1): `KitsRoot10` only, no WDK |
| `...\Control\Terminal Server` | `fDenyTSConnections = 0` (inbound RDP allowed) |

## 8. Boot configuration

**Gap - not captured, and not capturable over the remote session.**
`bcdedit /enum all` needs elevation. Two attempts on 2026-09-22 ended as
"cancelled by the user" with no prompt ever shown: Windows draws UAC on the
**secure desktop**, which Chrome Remote Desktop does not transmit. The only
workarounds are Group Policy changes to UAC's secure-desktop behaviour -
system changes, deliberately not made.

Established from unprivileged sources instead: `SystemStartOptions` carries
**no TESTSIGNING, no DEBUG and no NOINTEGRITYCHECKS**, and
`SecureBoot\State\UEFISecureBootEnabled` is `1`. Completing this section needs
a local console session; the script for it is `18-elevated-gaps-script.ps1`,
which also covers `Confirm-SecureBootUEFI`, Defender exclusions and the
WUDFHost mapping.

## 9. Processes and remote session state

| item | value |
|---|---|
| sessions | `services` (0, disconnected), **`console` (1, active, SRPPC3)**, `rdp-tcp` listener, one more listener |
| current session | **Console** |
| RDP | inbound allowed (`fDenyTSConnections = 0`), listening; **no established RDP connection** |
| **Chrome Remote Desktop** | **active**: `remoting_host.exe` PID 7324 (1221 s CPU) with an established connection to `74.125.247.128:3478`, plus PID 5252 and `remoting_desktop.exe` PID 18724 |
| TeamViewer | service running, listening on `127.0.0.1:5939`; no session |
| spacedesk | service running, listening on `0.0.0.0:28252`; no display attached |
| other capture/overlay | Intel Graphics Software service; Game Bar `AppCaptureEnabled = 1`; OBS installed but **not running** |
| GPU engine activity | every non-zero counter on **LUID `0x0000f101`** (the Arc); the UHD 770 idle |
| heaviest processes | `remoting_host` 1221 s, Chrome (several, 100-870 s), `Code`, `xampp-control`, `aida64`, `claude`, `scrcpy_tray`, `tixati` |
| Defender | real-time protection **on**, tamper protection on, quick scan 6 days old, full scan 395 days old; exclusions unreadable unelevated |
| Windows Update | no `RebootRequired` key; **`PendingFileRenameOperations` present**; last update KB5126256 (2026-09-09) |

## 10. Software and development environment

| tool | version |
|---|---|
| Git | 2.47.1.windows.1 |
| Node / npm | v24.15.0 / 11.12.1 |
| Claude Code | 2.1.278 |
| Python | 3.10.11 |
| FVM / Flutter | 4.1.2 / 3.44.8 (stable, rev 058e0af2c2) |
| Visual Studio | Community 2022 17.14.36212.18; Build Tools 2019 16.11.36128.20 |
| Windows SDK | 10.0.19041.5609 and 10.0.26100.3916 |
| **WDK / EWDK** | **not installed** - no `km`, `wdf` or `um\iddcx` headers, no WDK build props, no `inf2cat` |
| adb | 1.0.41 / 36.0.0-13206524 (pinned copy; other copies exist under the Android SDK and scrcpy) |
| scrcpy | 3.3.4 (+ ScrcpyGUI 4.1.0) |
| Docker | 29.1.5 |
| VirtualBox | 7.1.4 |
| BlueStacks | 5.21.610.1003 |
| OBS Studio | 31.0.1 |
| spacedesk | 2.2.32.0 |
| TeamViewer | 15.69.5 |
| Chrome Remote Desktop | 154.0.8037.40 |
| Intel Graphics Software | 26.8.2209.3 |

## 11. Network

Adapters, IPv4 configuration, listening ports and firewall profile states are in
`13-network.txt`. Host address at capture: **192.168.0.103**. Relevant listeners:
3389 (RDP), 5939 (TeamViewer, loopback), 28252 (spacedesk).

## 12. Project state

| item | value |
|---|---|
| branch | `docs/D-09-host-w1-w6` |
| HEAD | `76ca34e` - docs: capture-baseline records adapter LUIDs and GPU pinning (W-4) |
| `main` | `eaa666f` - untouched |
| working tree | clean except this untracked evidence folder |

## 13. Checksums

`15-checksums.txt` holds SHA-256 for VP-002, this runbook, the validation README,
`capture-baseline.ps1`, `fetch-adb.ps1`, the adb lock file and the three adb
binaries, ADR, SRS, `verify.ps1`, `verify-full.ps1`, the capture script itself and
the Windows ISO (`a887cfb3...25e9`, verified twice this session).

## 14. Storage

| disk | device | size | layout |
|---|---|---|---|
| disk0 | TOSHIBA HDWD320, serial `34D2S2TYSBWJ`, SATA, GPT | 1863.0 GB | p1 **D:** 931.5 GB @ 1048576 - p2 **E:** 731.5 GB @ 1000199946240 - **214,750,552,064 bytes (200.002 GB) unallocated** |
| disk1 | Samsung 970 EVO Plus 1TB, serial `0025_385A_31B2_CDD4.`, NVMe, GPT | 931.5 GB | EFI 0.1 GB, MSR, **C:** 930.9 GB (boot), Recovery 0.5 GB |
| disk2 | StoreJet, serial `YWL749NW`, USB, MBR | 931.5 GB | **F:** 931.5 GB |

| volume | label | filesystem | size | free | BitLocker |
|---|---|---|---|---|---|
| C: | - | NTFS | 930.9 GB | 44.3 GB | off (2) |
| D: | Data | NTFS | 931.5 GB | 31.2 GB | off (2) |
| E: | Documents | NTFS | 731.5 GB | 269.3 GB | off (2) |
| F: | Transcend | NTFS | 931.5 GB | 18.7 GB | off (2) |

## 15. Baseline summary

| Area | Current state | Important for rollback? |
|---|---|---|
| Secure Boot | **ON** (registry `1`; unprivileged read) | **Yes** - firmware setting, restored only in the BIOS |
| TESTSIGNING | **OFF** - absent from `SystemStartOptions` | **Yes** - `bcdedit /set testsigning off` would undo it |
| BCD | **not captured** - elevation unavailable over the remote session | **Yes** - capture from the console before any boot change |
| Drivers | Arc 32.0.101.8737, UHD 32.0.101.7088, spacedesk 10.2.398.176, TeamViewer monitor 11.24.54.284; no display filters | **Yes** - a new driver adds a store package and a class subkey |
| Driver Store | full `pnputil` package list captured | **Yes** - the comparison point for anything added later |
| Services | chromoting, spacedesk, TeamViewer, Intel graphics, Defender, Update, Hyper-V, WSL all running | Yes - start types recorded, so a stopped service can be restored |
| Devices | 2 physical GPUs + 1 phantom spacedesk adapter; 1 monitor + 1 phantom | Yes - for spotting new display devices |
| Registry | the keys in section 7 | Partly - values recorded, but restoring them is manual |
| GPU | Arc `0xf101` drives everything; UHD `0xf513` idle; Basic Render `0xf4d4` software | **Yes** - the W-4 baseline LUID for every later run |
| Display paths | exactly **1** active path, BenQ 1920x1080 @ 60 Hz, HDMI, on the Arc | **Yes** - any extra path means a virtual display appeared |
| Processes | Chrome Remote Desktop active; no RDP or TeamViewer session | Yes - for W-7 |
| Network | 192.168.0.103; 3389, 5939, 28252 listening | No - informational |
| Storage | disk0 has 200.002 GB unallocated; C:/D:/E:/F: as above; BitLocker off everywhere | **Yes** - any partition change is measured against this |

## KNOWN PRE-EXPERIMENT STATE

**Facts captured from the machine.** Everything in sections 1-15 was read from
this host at 2026-09-22 19:23-19:26 local time, unelevated, by
`00-capture-script.ps1`. The raw files are the primary record; the tables above
are a summary of them.

**Intentionally not captured.**

| item | why |
|---|---|
| The full registry | only the D-09-relevant keys, as instructed |
| File contents, user data, documents | irrelevant to D-09 and private |
| Defender exclusions, `bcdedit` output, `Confirm-SecureBootUEFI` | need elevation, which cannot be granted over Chrome Remote Desktop (secure-desktop UAC); attempted twice on 2026-09-22 |
| WUDFHost hosted-driver mapping | runs as LocalSystem; modules unreadable unelevated, and elevation is unavailable remotely (above). Matters for D9-6, which attributes CPU to WUDFHost |
| Event logs, scheduled tasks, installed Windows features | not needed to detect D-09 changes |
| A disk image | out of scope - this is documentation, not a backup |

**Cannot be restored from this document alone.**

| item | why |
|---|---|
| Secure Boot, and any other firmware setting | lives in UEFI NVRAM; only the BIOS menu restores it |
| The boot configuration store | not captured at all here; a change to it must be undone deliberately |
| An installed driver | uninstalling leaves store packages, class subkeys and phantom devices; only a disk image restores the previous state truly |
| Display topology history under `GraphicsDrivers\Configuration` | Windows rewrites it as displays come and go |
| Anything a reboot or Windows Update changes in between | the snapshot is a moment, not a lock |
| The daily installation as a whole | **there is no image of C:** - 893 GB used, 44 GB free, nowhere to store one |

**Therefore:** this snapshot supports *detecting* and *reasoning about* changes.
It does not enable rollback. That is exactly why VP-002 W-3 requires a separate,
imageable installation for the candidate drivers.
