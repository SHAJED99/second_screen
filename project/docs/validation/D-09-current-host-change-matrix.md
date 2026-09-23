---
updated: 2026-09-24
status: read-only analysis - no change executed, no approval implied
before state: evidence/current-host-baseline-20260922-1923.md at commit b0a4cf8
question: can VP-002 run on the daily Windows installation, accepting a documented W-3 deviation?
---

# D-09 on the current Windows installation - change and rollback matrix

The daily installation (`SRPPC3`, Windows 10 Pro 22H2 build 19045.6466) is the
BEFORE state, captured read-only on 2026-09-22 19:23 and committed at `b0a4cf8`.
Nothing in this document has been executed.

## 1. Can both candidates be built, installed, measured, removed and compared here?

| step | on this installation | limit |
|---|---|---|
| **build** M1-A | nothing to build - VDD ships a signed release | none |
| **build** M1-B | yes, with the EWDK mounted (A-3); installs nothing | none |
| **install** M1-A | yes; VDD is vendor-signed, so no test-signing needed | adds a display driver to the daily host |
| **install** M1-B | yes, but only after Secure Boot off + test-signing on + a test certificate | needs firmware and boot changes |
| **measure** both | yes, with background controls | noisier than a clean host; the Test Mode watermark is drawn into every frame |
| **remove** both | drivers yes; **the installation is not returned to its before state** - see section 5 | |
| **compare** both | **this is where it breaks** | the second candidate necessarily runs on a host the first has already modified (W-3). The comparison remains possible, but its equal-footing claim is weakened, and the weakening cannot be measured |

**Answer.** Every mechanical step is possible. The *comparison* carries a
deviation that no procedure on this host removes: W-3 exists precisely because
"uninstalled" is not "never installed".

Two points in the deviation's favour, recorded so the decision is fair:
- Both candidates would run under the **same** boot configuration (Secure Boot
  off, test-signing on), so S-3's same-environment rule holds for the flags.
- The Test Mode watermark is present for **both**, so it biases both equally,
  though it does alter dirty-rect behaviour that D9-7 counts.

And against it: leftovers are **asymmetric**. Whichever candidate runs second
sees the other's driver store package, class subkey, phantom device and
topology history. Running order cannot cancel this out; it only chooses which
candidate is disadvantaged.

## 2. Change and rollback matrix

Before-state values are from the baseline unless marked otherwise.

### C-1 Secure Boot off
| field | value |
|---|---|
| before | **ON** - `UEFISecureBootEnabled = 1`; `UEFICA2023Status = NotStarted` |
| change | MSI BIOS -> Secure Boot -> Disabled |
| rollback | BIOS -> Enabled; verify `Confirm-SecureBootUEFI` is True |
| exact? | **Yes** - a boolean firmware setting |
| reboot | yes, twice |
| console | **yes** - firmware is unreachable remotely |
| risk | low. BitLocker is off on all volumes, so no recovery prompt. Anti-cheat and some DRM refuse to run while it is off |

### C-2 TESTSIGNING on
| field | value |
|---|---|
| before | **OFF** - `SystemStartOptions` = `NOEXECUTE=OPTIN HYPERVISORLAUNCHTYPE=AUTO NOVGA`; no TESTSIGNING, DEBUG or NOINTEGRITYCHECKS. Full BCD **not captured** (elevation unavailable remotely) |
| change | `bcdedit /set testsigning on` - writes the daily installation's boot store on disk1's EFI partition |
| rollback | `bcdedit /set testsigning off`, then `bcdedit /deletevalue {current} testsigning`; reboot; verify the flag is gone |
| exact? | **Unverifiable** - there is no BEFORE capture of the BCD to compare against. The flag can be cleared; that the store is byte-identical cannot be shown |
| reboot | yes, both ways |
| console | yes - elevation |
| risk | moderate. Test Mode watermark on the desktop and in captured frames; unsigned drivers become loadable; some DRM/anti-cheat refuse |

### C-3 Test certificate into the machine stores
| field | value |
|---|---|
| before | `LocalMachine\Root` **60** certificates, `LocalMachine\TrustedPublisher` **7**, `TrustedPeople` 0. No self-signed test-like certificate present |
| change | import one self-signed certificate into Root and TrustedPublisher |
| rollback | `certutil -delstore Root <thumbprint>`; `certutil -delstore TrustedPublisher <thumbprint>`; verify the counts return to 60 and 7 |
| exact? | **Yes**, if the thumbprint is recorded and both stores are re-counted |
| reboot | no |
| console | yes - elevation |
| risk | moderate while present: a root you generated is trusted machine-wide. Keep the private key offline; delete both entries when done |

### C-4 EWDK build environment
| field | value |
|---|---|
| before | VS Community 2022 17.14, Build Tools 2019, SDK 10.0.19041.5609 + 10.0.26100.3916, **no WDK** (no `km`, `wdf`, `um\iddcx`, no `inf2cat`) |
| change | mount the EWDK ISO; build in a scratch folder |
| rollback | dismount; delete the folder |
| exact? | **Yes** - nothing is installed, no registry or system file is written |
| reboot | no |
| console | only if `Mount-DiskImage` prompts for elevation |
| risk | very low - the safest item here |

### C-5 Install M1-A (VDD, vendor-signed)
| field | value |
|---|---|
| before | **100** driver-store packages; display class subkeys `0000`-`0005` (0003 Arc/oem14, 0004 UHD/oem11, 0005 spacedesk/oem96); 3 DXGI adapters; **1** active display path |
| change | adds an `oemNN.inf` package, a class subkey, a display device, a second active display path, a service, and its `adapter.txt` |
| rollback | remove the device; `pnputil /delete-driver oemNN.inf /uninstall /force`; remove phantom devices; re-count packages (expect 100) and class subkeys (expect `0000`-`0005`) |
| exact? | **No.** The class subkey index advances, phantom devices persist until removed by hand, and topology history is rewritten |
| reboot | not strictly; recommended before measuring |
| console | yes - elevation; the new display also disturbs any remote view |
| risk | moderate: a second monitor appears, windows may move, and the uninstall leaves traces |

### C-6 Install M1-B (own IddCx driver, test-signed)
| field | value |
|---|---|
| before | as C-5, plus no test-signed driver has ever been installed |
| change | as C-5; additionally depends on C-1, C-2, C-3 |
| rollback | as C-5, and it must happen **before** C-2 and C-1 are undone |
| exact? | **No** - same reasons as C-5 |
| reboot | recommended |
| console | yes |
| risk | **highest**. Prototype driver code in WUDFHost; a fault takes displays down (user-mode, not a bugcheck). Its WUDFHost may pool with spacedesk's driver, blurring D9-6's CPU attribution |

### C-7 Adapter and workload pinning
| field | value |
|---|---|
| before | `HKCU\...\DirectX\UserGpuPreferences` holds exactly three values: two BlueStacks paths (`GpuPreference=2`) and `GraphicsFeaturesNotificationConfig = 1` |
| change | add one value per workload executable; set VDD's `adapter.txt` to the Arc LUID `0x00000000_0x0000f101`; M1-B calls `IddCxAdapterSetRenderAdapter` |
| rollback | delete the added values; the baseline lists the exact three to keep |
| exact? | **Yes** |
| reboot | no |
| console | **no** - per-user registry |
| risk | very low |

### C-8 Background controls during runs
| field | value |
|---|---|
| before | running: `chromoting`, `spacedeskService`, `TeamViewer`, `IntelGraphicsSoftwareService`, `WinDefend`, `wuauserv`/`UsoSvc`, `vmms`, `vmcompute`, `WSLService`; Chrome, VS Code, aida64, xampp, OneDrive, Adobe CC, Lightshot, BlueStacks services, `scrcpy_tray`; Windows Update not paused; Defender real-time on |
| change | stop services and close applications for the duration; pause Windows Update; disconnect the remote session |
| rollback | start the services again, or reboot; resume Windows Update. Start types are recorded, so nothing needs re-configuring |
| exact? | **Yes**, provided services are *stopped*, never *disabled* |
| reboot | no |
| console | yes in practice - stopping `chromoting` or disconnecting ends remote access until someone is physically present |
| risk | self-lockout. Also: Defender left running injects unpredictable CPU spikes into 60-second runs, and VP-002 keeps every sample |

### C-9 Remove spacedesk and the TeamViewer monitor driver (only if W-2 is applied strictly)
| field | value |
|---|---|
| before | spacedesk 2.2.32.0 with 8 driver packages (`oem83/84/94/95/96/97/98/99`), services, and an adapter that **appears and disappears at runtime**; TeamViewer 15.69.5 with `oem57.inf` staged and no device present |
| change | uninstall spacedesk; remove `oem57.inf` |
| rollback | reinstall from the vendors |
| exact? | **No.** Reinstalling produces a different install order, different `oemNN` numbers and different leftovers. Your spacedesk configuration and pairings are not preserved by this document |
| reboot | yes for a clean removal |
| console | yes |
| risk | **high to you personally** - you lose working software to satisfy a methodology rule |

### C-10 Windows Update control
| field | value |
|---|---|
| before | not paused; `wuauserv` Manual/Running, `UsoSvc` Auto/Running; **`PendingFileRenameOperations` present**; last update KB5126256 (2026-09-09) |
| change | pause updates for the measurement window |
| rollback | resume |
| exact? | yes |
| reboot | no |
| console | yes - elevation |
| risk | low. Leaving it unpaused is the real risk: an update between candidates changes the build and breaks S-3 |

### C-11 Device side (glass-to-glass only, optional under W-8)
| field | value |
|---|---|
| before | D3 authorised over USB; `com.tabbridge.tabbridge` **not installed** |
| change | install the measurement decoder APK; Play Protect prompts (PI-1) |
| rollback | `adb uninstall`; verify with `pm list packages` |
| exact? | yes, for the package. Any Play Protect decision the owner makes is theirs and is logged |
| reboot | no |
| console | no, but someone must tap the prompt on the phone |
| risk | none to Windows |

### C-12 W-3 image and restore
| field | value |
|---|---|
| before | C: 930.9 GB with **44.3 GB free**; no image exists; E: has 269.3 GB free |
| change | **not possible** - C: cannot be imaged anywhere, and restoring it would wipe the daily system |
| rollback | n/a |
| exact? | n/a |
| reboot | n/a |
| console | n/a |
| risk | this is the deviation itself |

## 3. Route comparison

| dimension | current installation | clean 200 GB installation |
|---|---|---|
| W-1 fresh minimal host | **no** - 100 driver packages, ~20 background apps | yes |
| W-2 no other indirect display driver | **no**, unless C-9 removes your software | yes |
| W-3 image + restore between candidates | **impossible** | yes - small enough to image to E: |
| S-1/S-3 same boot configuration | yes, but applied to the daily system | yes, contained |
| W-4 one adapter | yes, by pinning, either way | yes |
| W-6 pinned adb only | no - SDK and scrcpy copies, OEM USB packages | yes |
| risk to daily Windows | **real and partly irreversible** | **none** |
| console visits needed | at least one (C-1, C-2, C-8) | exactly one |
| effort saved by choosing it | the Windows installation itself (~1 hour) | - |
| evidence quality | deviations on W-1, W-2, W-3, W-6; unquantifiable asymmetry | as designed |

The 200 GB region is already prepared. The only thing the current-host route
saves is the installation itself, and it needs a console visit anyway.

## 4. What cannot be safely reverted

| # | item | why |
|---|---|---|
| 1 | The pre-driver state of the daily installation | no image exists; uninstall is not restore |
| 2 | The BCD's exact prior contents | never captured - elevation is unavailable over Chrome Remote Desktop |
| 3 | Display class subkey numbering | indices advance; removing a driver does not renumber them |
| 4 | Display topology history | `GraphicsDrivers\Configuration`, `Connectivity`, `MonitorDataStore` are rewritten as displays come and go; they are ACL-protected and read as empty unelevated, so even the BEFORE value is unknown |
| 5 | Phantom device records | removable one by one, but only if someone notices them |
| 6 | spacedesk, if C-9 is taken | reinstalling gives a different configuration and different package numbers |
| 7 | Driver-store package numbering | the next install takes `oem100`, not a reused number |
| 8 | Anything Windows Update changes in between | the snapshot is a moment, not a lock |

## 5. How a rollback would be verified

Against the baseline, not from memory: `05-drivers-all-pnputil.txt` (100
packages), `08-devices.txt` (present and phantom devices), `09-registry.txt`
(class subkeys, GPU preferences), `03-gpu-display.txt` (3 DXGI adapters, 1
active display path), `01-system.txt` (Secure Boot, start options), plus
certificate store counts of 60 and 7. A rollback that does not reproduce those
numbers is incomplete, and items 2-4 above cannot be verified at all.

## 6. What this document does not do

It takes no decision and recommends no change. The trade is: **one console
visit and a clean host, versus permanent minor changes to the daily
installation plus evidence carrying four documented deviations.** That is the
owner's call.
