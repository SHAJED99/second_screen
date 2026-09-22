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

## 3. Steps

| # | who | action | destructive |
|---|---|---|---|
| 1 | agent | this runbook; `harness/d09/capture-baseline.ps1` (read-only) | no |
| 2 | agent | **done 2026-09-22**: E: shrunk by 200 GB; the space is left unallocated for setup | **done** |
| 3 | owner | write `Windows.iso` to a spare USB stick (Rufus or the Media Creation Tool) | formats the stick |
| 4 | owner | power off; **disconnect disk1 (the NVMe) and disk2 (the USB disk)**. disk0 stays, since it holds the target space; with no other disk attached, setup cannot write to the daily EFI partition or add itself to the daily boot menu | physical |
| 5 | owner | custom install onto the target only; local account; no OEM suites, phone tools, spacedesk, TeamViewer, remote-desktop tools | formats the target |
| 6 | owner | Arc A770 driver — the version is recorded (W-4); activation state recorded (an unactivated desktop draws a watermark into every frame) | no |
| 7 | owner | pin the workload apps to the Arc A770 in Windows' graphics settings; record every GPU's model, driver version and LUID (W-4). No firmware change | no |
| 8 | owner | reconnect the disks; choose the installation from the firmware boot menu (F11), never from the daily boot manager | physical |
| 9 | owner | in the D-09 install: inbound Remote Desktop off (W-7) | no |
| 10 | owner | `fetch-adb.ps1 -OutputDir C:\d09\adb *> fetch-adb.txt` — the pinned adb only (W-6) | no |
| 11 | owner | first disk image, before any candidate install (W-3, A-4) | writes the image |
| 12 | owner | elevated: `capture-baseline.ps1 -AdbDir C:\d09\adb`, from the repo on E: or a USB copy; the files land in `evidence/d09/baseline/` with `fetch-adb.txt` beside them | no |
| 13 | agent | read-only readiness audit of `baseline/` against W-1..W-8 | no |

Not host preparation: Secure Boot off and test-signing on (S-1) come before
the first candidate install, under A-5 — both candidates share that boot
configuration (S-3), and the baseline's `os.txt` is captured again then.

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
