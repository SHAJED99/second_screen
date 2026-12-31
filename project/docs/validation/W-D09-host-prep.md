---
updated: 2026-09-22
status: preparation — nothing installed; approvals A-1..A-5 pending
covers: VP-002 §2 W-1..W-8, §3 S-1..S-3, §7 step 1
---

# W-D09 host preparation

The approved PC (VP-002 F-8) gets a **second, fresh Windows installation**
for D-09. The daily installation is never modified — no uninstall, no
`bcdedit`, no driver change, no boot-menu entry added to it.

## 1. Read-only facts (2026-09-22)

| item | value |
|---|---|
| PC | MSI MS-7E07, i5-13600K, 32 GB, TPM 2.0 (Intel PTT), UEFI — Windows 11 eligible |
| disk1 | Samsung 970 EVO Plus 1 TB NVMe — daily C: **and its EFI partition**; nothing unallocated |
| disk0 | Toshiba 2 TB HDD — D: (31 GB free), E: (469 GB free, holds this repo); nothing unallocated |
| disk2 | StoreJet 1 TB USB — F: (19 GB free) |
| BitLocker | off on every volume — firmware changes trigger no recovery prompt |
| GPUs | Arc A770 (drives the BenQ GW2283, HDMI, 1920×1080 @ 60 Hz) + UHD 770 (no output) |

## 2. Approvals — each is the owner's, before the step that needs it

| # | decision | options | note |
|---|---|---|---|
| A-1 | OS (W-1) | **Windows 10 22H2 x64** — chosen | media: `D:\SRPPC\Downloads\Windows.iso`, en-GB multi-edition, UEFI + BIOS bootable (§5); evidence labelled and scoped to Windows 10 / IddCx 1.5 |
| A-2 | storage (W-1) | **done** — E: shrunk by exactly 200 GB on 2026-09-22; 200.001 GB unallocated at the end of disk0 | E: 931.5 → 731.5 GB, 269.3 GB free, NTFS healthy; D: untouched; nothing created, deleted or formatted (§5) |
| A-3 | build environment (B-1) | **EWDK ISO mounted on the daily install** — chosen | installs nothing. VP-002 B-1 says "VS 2022 + WDK"; the EWDK carries its own matching build tools, SDK and WDK, so B-1 needs a one-line amendment — **not made yet** |
| A-4 | disk image (W-3) | **Rescuezilla live USB, image stored as a file on E:** — chosen | nothing installed on W-D09; E: is not formatted, repartitioned for the image, or otherwise altered — the image is one new file. Not created yet |
| A-5 | firmware (S-1) | **open** — Secure Boot off, for test-signing, before the first candidate install | **machine-wide**: also in effect when the daily install boots, unless switched back. The UHD 770 is **not** disabled: W-4 now pins the render adapter instead |
| A-6 | how W-D09 is operated (new) | **open** | the owner is away from the machine. A remote tool on W-D09 adds software to a minimal host and captures the screen, so it must be disconnected during runs (W-7's intent). Options: scripted runs collected afterwards; a remote tool used only between runs; or physical operation |

## 3. Installation runbook

Nothing below is executed without the owner's approval at the gate that
precedes it. Every phase ends with a verification that must pass before the
next begins. "Console" means at the machine itself: UAC prompts are invisible
over Chrome Remote Desktop, so every elevated step needs the physical console.

### P0 - before touching anything (no approval needed, no change)

| # | action |
|---|---|
| P0.1 | Confirm the baseline is committed: `current-host-baseline-20260922-1923.md` at `b0a4cf8` |
| P0.2 | Confirm disk0 still shows **214,750,552,064 bytes (200.002 GB) unallocated**, D: 931.5 GB, E: 731.5 GB |
| P0.3 | Confirm the ISO still hashes to `a887cfb353f0d55d5edc17398cd457118697c9fa4f4f5000945672a7883925e9` |
| P0.4 | Copy anything irreplaceable off E: - the shrink is done, but setup will see E: in its partition list |

### P1 - installer stick (GATE: owner approval; erases the stick only)

| # | action |
|---|---|
| P1.1 | Identify the stick: `Get-Disk | Where-Object BusType -eq 'USB'` - check size and model, twice |
| P1.2 | Elevated: `Clear-Disk -Number <N> -RemoveData -Confirm:$false`; `Initialize-Disk -Number <N> -PartitionStyle MBR`; `New-Partition -DiskNumber <N> -UseMaximumSize -IsActive -AssignDriveLetter | Format-Volume -FileSystem FAT32 -NewFileSystemLabel WIN10D09 -Confirm:$false` |
| P1.3 | Mount the ISO read-only and copy its contents to the stick (`install.esd` is 3.88 GB, under FAT32's limit), then dismount |
| P1.4 | **Verify:** the stick holds `setup.exe`, `sources\install.esd` and `efi\boot\bootx64.efi` |

Secure Boot stays **on** for this: the media is Microsoft-signed and boots with it.

### P2 - isolate the disks (GATE: owner approval; physical, no data change)

| # | action |
|---|---|
| P2.1 | Shut down fully. Unplug mains power |
| P2.2 | **Remove disk1**, the Samsung 970 EVO Plus M.2 - one screw. This is what guarantees setup cannot touch the daily EFI partition or boot menu |
| P2.3 | **Unplug disk2**, the StoreJet, and every other USB storage device except the stick |
| P2.4 | **Leave disk0 connected** - it holds the target space |
| P2.5 | **Verify** at the BIOS boot menu: only the Toshiba and the stick are listed |

### P3 - install Windows (GATE: owner approval; formats the target region only)

| # | action |
|---|---|
| P3.1 | Power on, tap **F11**, choose the **UEFI:** entry for the stick. Do not enter BIOS setup; change no firmware setting |
| P3.2 | English (United Kingdom) -> Install now -> **"I don't have a product key"** -> **Windows 10 Pro** (index 6) -> accept the licence |
| P3.3 | **Custom: Install Windows only (advanced)** |
| P3.4 | **Partition rule.** Only Drive 0 may appear, with exactly three entries: Partition 1 ~953,869 MB (D:), Partition 2 ~749,057 MB (E:), **Unallocated Space ~204,801 MB**. Select **Unallocated Space** -> New -> Apply -> OK -> select the new ~199 GB Primary partition -> Next. **Never** press Delete, Format or Extend |
| P3.5 | **STOP and report if:** more than one drive appears; the unallocated entry is missing or is not ~204,801 MB; the data partitions are not ~953,869 MB and ~749,057 MB; the disk total is not ~1,907,729 MB |
| P3.6 | At OOBE: **local account** ("I don't have internet" / "Continue with limited setup", or "Domain join instead"); decline every optional telemetry toggle |
| P3.7 | Install nothing else. No OEM suites, phone tools, spacedesk, TeamViewer, remote-desktop software, browsers or utilities |

### P4 - minimal setup of the D-09 host (GATE: owner approval)

| # | action | W-row |
|---|---|---|
| P4.1 | Arc A770 driver; record the version. Prefer the same 32.0.101.8737 the daily host runs, for comparability | W-4 |
| P4.2 | Record activation state. An unactivated desktop draws a watermark into every captured frame | - |
| P4.3 | Turn **inbound Remote Desktop off** | W-7 |
| P4.4 | Copy the repo (or `packaging\adb` + `harness\d09`) across; run `fetch-adb.ps1 -OutputDir C:\d09\adb *> fetch-adb.txt` | W-6 |
| P4.5 | Pin the workload apps to the Arc in Graphics settings once they exist | W-4 |
| P4.6 | **Verify:** exactly one active display path; no indirect display driver in the store; only the pinned adb present | W-2, W-6 |

### P5 - first image, then baseline (GATE: owner approval; writes one file to E:)

| # | action |
|---|---|
| P5.1 | Boot the Rescuezilla live USB; image the D-09 partitions **to a file on E:** - E: is not formatted, repartitioned or otherwise altered |
| P5.2 | Record the tool version, the image path and its size |
| P5.3 | Back in the D-09 install, elevated at the console: `capture-baseline.ps1 -AdbDir C:\d09\adb` |
| P5.4 | Also run `18-elevated-gaps-script.ps1` there - `bcdedit`, Secure Boot, Defender, WUDFHost - which the remote session could not capture |
| P5.5 | Agent performs a read-only readiness audit of `baseline/` against W-1..W-8 |

### P6 - reconnect and restore normal use (GATE: owner approval; physical)

| # | action |
|---|---|
| P6.1 | Shut down; refit disk1 and reconnect disk2 |
| P6.2 | Boot the daily installation from the **firmware boot menu (F11)**, never by editing the daily boot store |
| P6.3 | **Verify:** the daily Windows boots normally; D: and E: intact; `main` and the repo untouched |

Later, and **not** part of this preparation: Secure Boot off plus test-signing
on (S-1, A-5), then the candidate installs. Both candidates share that boot
configuration (S-3), and `os.txt` is captured again once it is set.

## 4. What the baseline files show

| file | W-row |
|---|---|
| `os.txt` | W-1 build + IddCx, S-3 Secure Boot / test-signing / Memory Integrity, W-7 sessions |
| `display-drivers.txt`, `drivers-all.txt` | W-2 driver store, display/monitor devices, active paths |
| `gpu.txt`, `dxdiag.txt` | W-4 — every GPU with model, driver version and LUID, plus the pinning settings |
| `monitor.txt` | W-5 |
| `adb.txt`, `fetch-adb.txt` | W-6 |

## 5. Storage layout for A-2 — shrink done, nothing else

| item | value |
|---|---|
| disk0 | GPT, 1863 GB: partition 1 = D: (931.5 GB), partition 2 = **E: (931.5 GB, last on the disk, 469.2 GB free)** |
| the ISO | 4.57 GB, `ESD_ISO`, amd64, `vb_release`, en-GB, multi-edition (`install.esd`, no `ei.cfg`), boots UEFI and BIOS. setup 10.0.19041.1 — Windows 10 media of the 22H2 line. The exact image build needs one elevated `dism /Get-WimInfo` |
| done | E: shrunk from its end by **200 GB** (214,748,364,800 bytes) → 731.5 GB at offset 1000199946240; **200.001 GB unallocated** at the end of disk0. Windows setup will create its own EFI, MSR, OS and recovery partitions inside that space |
| isolation | the D-09 installation gets **its own EFI partition on disk0**; the daily EFI partition on disk1 is never written, and no entry is added to the daily boot menu. Installations are chosen with the firmware boot menu (F11) |
| restore (W-3) | Rescuezilla images the D-09 partitions into a file on E: — no repartition, no format |

**Risks to existing E: data**

| # | risk | mitigation |
|---|---|---|
| R-1 | a shrink is a repartition; a power loss or a fault during it can damage the volume | copy irreplaceable E: data elsewhere first (this repo included) before the shrink |
| R-2 | immovable files can cap the shrink well below 469 GB | one elevated `Get-PartitionSupportedSize -DriveLetter E` says how much actually moves, before anything is changed |
| R-3 | disk0 must stay connected during setup, so E: is visible in the partition list and one wrong click would destroy it | install only into the entry named "Unallocated Space", after checking its size matches the shrink; never use Format or Delete in setup |
| R-4 | the D-09 OS and E: share one spinning HDD — background I/O and seek latency reach the measurements | recorded as a limitation in each VR; identical for both candidates, so the comparison stays fair |
| R-5 | native-boot VHDX would avoid repartitioning, but it adds an entry to the **daily** boot manager | rejected: the daily installation stays untouched |
