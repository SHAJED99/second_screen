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
| A-1 | OS (W-1) | Windows 11 x64, current release · Windows 10 22H2 | both permitted; evidence is labelled and scoped either way |
| A-2 | storage (W-1) | a new internal SSD · shrink E: on the HDD | shrinking is a repartition; no existing disk has free space |
| A-3 | build environment (B-1) | EWDK ISO mounted on the daily install · WDK installed on the daily install · WDK inside the D-09 install | the EWDK is self-contained: mounting it installs nothing |
| A-4 | disk image (W-3) | Rescuezilla/Clonezilla live USB — nothing installed on W-D09; image to a separate partition of the new SSD, to E:, or to an external disk | the tool and the image location are recorded |
| A-5 | firmware (W-4, S-1) | UHD 770 off; later Secure Boot off for S-1 | **machine-wide**: also in effect when the daily install boots, unless switched back |

## 3. Steps

| # | who | action | destructive |
|---|---|---|---|
| 1 | agent | this runbook; `harness/d09/capture-baseline.ps1` (read-only) | no |
| 2 | owner | fit the new SSD, or shrink E: (A-2) | **yes** |
| 3 | owner | installation media from Microsoft's Media Creation Tool on a spare USB stick (A-1) | formats the stick |
| 4 | owner | power off; **disconnect disk1 (NVMe) and disk0 (HDD)**, so setup can neither write to the daily EFI partition nor add itself to the daily boot menu | physical |
| 5 | owner | custom install onto the target only; local account; no OEM suites, phone tools, spacedesk, TeamViewer, remote-desktop tools | formats the target |
| 6 | owner | Arc A770 driver — the version is recorded (W-4); activation state recorded (an unactivated desktop draws a watermark into every frame) | no |
| 7 | owner | firmware: UHD 770 off (A-5) | firmware |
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
| `gpu.txt`, `dxdiag.txt` | W-4 |
| `monitor.txt` | W-5 |
| `adb.txt`, `fetch-adb.txt` | W-6 |
