---
updated: 2026-09-22
status: procedure — NOT EXECUTED, NOT READY (see §10)
covers: ADR D-09 (R-14, R-19) · comparative evidence only — produces no SRS value
host class required: W-D09 (below)
---

# VP-002 — the D-09 Mode 1 measurement gate

D-09 chooses between the two live Mode 1 candidates (ADR §3). This procedure
produces the evidence for that choice. **It decides nothing**, sets no
pass/fail thresholds and adds no candidate. Numbers are recorded as measured;
the decision is the product owner's, afterwards.

| candidate | display | frames leave via | source |
|---|---|---|---|
| **M1-A** | VDD (Virtual-Display-Driver, MIT), adopted unmodified | **F2** Desktop Duplication against the VDD monitor | ADR §3, `mode1-display.md` A2/F2 |
| **M1-B** | TabBridge-owned IddCx driver from Microsoft's IndirectDisplay sample (MIT) | **F1** IddCx swapchain inside the driver | ADR §3, `mode1-display.md` A1/F1 |

## 1. Established — not re-measured, not reopened

| # | fact | source |
|---|---|---|
| F-1 | R-14 needs a real display driver; DDA-only, Miracast sink and a WDDM miniport are struck | ADR §3, `mode1-display.md` A4–A6 |
| F-2 | IddCx drivers run user-mode; a crash does not take down the machine | `mode1-display.md` step 1 |
| F-3 | Choosing VDD largely commits to DDA (F2); swapchain (F1) is the reason to own the driver | `mode1-display.md` step 3 |
| F-4 | F2 is described as one extra copy versus F1 — **stated by research, not yet measured by us** | `mode1-display.md` F1/F2 |
| F-5 | Shipping either needs a signed driver package; closed-source means an EV certificate + attestation (D-01, C1). **Not procured** | ADR D-01, validation README |
| F-6 | Device geometry is read natively (BE-03) and turned into aspect-locked options (BE-12). D3: 1080×2400 @ 440 dpi; Pixel 8 Pro: 1008×2244 @ 360 dpi | BE-03/BE-12 tests |
| F-7 | Applying a resolution to the driver is D-09-gated; FE-05 selects but does not apply | tasks.md gated table |
| F-8 | The **daily Windows installation** on the development PC (spacedesk's Graphics Adapter, TeamViewer's virtual monitor driver, OEM phone USB packages) cannot host this gate and is never modified for it. The same **physical PC** is approved as W-D09 hardware with a fresh installation (W-1). Windows 10 22H2 provides IddCx 1.5, at or above both candidates' declared minimums | `2026-09-21-environment.md` E1; 2026-09-22 host feasibility check |

## 2. W-D09 — the measurement host

| # | requirement | how it is verified | evidence |
|---|---|---|---|
| W-1 | **Windows 10 22H2 x64 or Windows 11 x64, bare metal** — a fresh, minimal installation on separate storage, or a separately restorable installation, on the approved PC (F-8); the daily installation stays untouched. The build's IddCx version must meet each candidate's declared minimum (M1-B sample: 1.4; M1-A VDD: 1.3); a build that does not is rejected, not worked around. Windows 10 is **not** treated as equivalent to Windows 11: the exact OS build and IddCx version are recorded for every run, every record and evidence file is labelled with them, and results are scoped to that environment | `winver`; IddCx version from `IddCxGetVersion` where a candidate logs it, else Microsoft's IddCx version table for the build; each driver's declared minimum | `baseline/os.txt`, repeated in each VR |
| W-2 | **No other indirect display driver** — no spacedesk, TeamViewer virtual monitor driver, Duet, Parsec, earlier VDD, leftover sample driver | `pnputil /enum-drivers`, `Get-PnpDevice -Class Display,Monitor`, the display list from `QueryDisplayConfig` | `baseline/display-drivers.txt` |
| W-3 | **Disk-image restore, not a VM.** A virtual GPU invalidates D9-4..D9-7. Image taken before the first install, restored between candidates, the tool recorded; W-2's capture repeated after every restore | restore log + repeated W-2 capture | `baseline/restore-<n>.txt` |
| W-4 | **One GPU does everything measured**: desktop composition, the indirect display's render adapter, the capture process's device and the physical output are the same adapter, identically for both candidates. Met either by leaving one GPU enabled, or, on a multi-GPU host, by pinning the render adapter in both candidates (M1-A: VDD's `adapter.txt`; M1-B: the same `IddCxAdapterSetRenderAdapter` call, a delta recorded under D9-9) and pinning the workload apps to that adapter. On the approved PC: the **Arc A770**, with the UHD 770 left enabled and idle. Every GPU present is recorded with model, driver version and **LUID** | `dxdiag /t`; the pinning settings; the H0 adapter LUID logged in every run | `baseline/dxdiag.txt`, `baseline/gpu.txt`, each run's raw data |
| W-5 | One physical monitor, as a user would have; its resolution and refresh rate recorded | Display Settings | `baseline/monitor.txt` |
| W-6 | The pinned adb (ADB-BIN 36.0.0) only. `fetch-adb.ps1` verifies the **archive** SHA-256 against `platform-tools.lock.json` (the lock pins only the archive); the SHA-256 of each extracted file is recorded. No other adb copy, no OEM phone USB driver package, no Zadig or libusb. **W-D09 is not W-CLEAN afterwards** — restore before any Q-13 V1 use | `fetch-adb.ps1` output + `Get-FileHash` of the extracted files | `baseline/adb.txt` |
| W-7 | Operated **locally**. No Remote Desktop session during any run — RDP brings its own indirect display adapter | observation | noted in each VR |
| W-8 | **Camera — optional** for the core gate. If present: it records the Android panel and the W-5 monitor in one shot, and its recording frame rate is recorded — one camera frame is the resolution of every glass-to-glass figure. If absent: glass-to-glass is recorded as **not collected**; the host-side measurements, including D9-5's host segment, are not blocked | camera settings | `camera.txt` |

## 3. Build machine and signing

| # | requirement | note |
|---|---|---|
| B-1 | Visual Studio 2022 + the **WDK** matching an installed Windows SDK. May be W-DEV; outputs copied to W-D09 | W-DEV today: VS 2022 and SDK 10.0.26100 present, **WDK not installed** |
| B-2 | A **test-signing certificate** generated on the build machine; the M1-B catalog signed with it; the certificate installed on W-D09 (Trusted Root + Trusted Publishers) | validation only — not shippable (F-5) |
| S-1 | W-D09 runs with **test-signing enabled**, which needs Secure Boot off — on the D-09 installation only, for M1-B validation only; never on the daily installation | required for M1-B |
| S-2 | M1-A uses VDD's upstream signed release, installed as shipped; version and SHA-256 recorded. Whether it installs without test-signing is **observed**, not assumed | A2 means adopting the upstream artefact |
| S-3 | Both candidates run under the **same** boot configuration (S-1's); Secure Boot, test-signing and Memory Integrity states recorded with every result | the comparison must not differ by environment |
| S-4 | The EV certificate is **not** needed for the gate — only for shipping | keeps the gate independent of procurement |

## 4. Prototype scope — throwaway, outside the product

Both prototypes live under `project/docs/validation/harness/d09/`, are never
linked into the app, and are **kept** there afterwards so every record can be
reproduced; each record names the commit it ran. Production code, contracts
and dependencies are untouched. This is prototype code, unlike the
stock-binaries-only sweep in `validation-plan.md`.

| part | M1-A | M1-B |
|---|---|---|
| display | upstream VDD release | IndirectDisplay sample, minimal delta only |
| mode list | VDD's own configuration mechanism | the sample's monitor-mode callbacks |
| frame source | DDA (`IDXGIOutputDuplication`) on the VDD output, in a capture process | swapchain frames in the driver, handed to a capture process |

**H0 — the equivalent point.** H0 is the moment the capture process **owns** a
complete frame: a D3D11 texture on the same GPU, which it may keep past the
next acquire, in the **fixture's input pixel format**. Whatever each path
needs to reach that — DDA's copy out of the duplication surface, M1-B's
cross-process handoff, any format conversion — is before H0 and is the
candidate's cost. H0's timestamp is QPC, taken in the capture process in both
candidates. M1-B's in-driver acquire time may also be logged, labelled
informational, never compared.

The capture process also records the **adapter LUID** of the H0 texture in
every run (W-4). A run whose LUID differs from the adapter established in
`baseline/gpu.txt` is **void** — it is re-run, never adjusted.

**The fixture** (encode → transport → decode → present) exists only to
measure glass-to-glass latency. It is the same build for both candidates, and
every part is recorded (encoder and settings, transport, decoder app build
hash) so the run can be repeated. It is **not a Q-03 or Q-05 choice**: fixture
numbers are never cited as Q-03/Q-05 evidence, and no fixture figure is
written into SRS N-04..N-06. The Android side is a measurement decoder, not
the renderer APK (whose content is D-09-gated).

**Play Protect (PI-1).** Installing the measurement decoder may raise Play
Protect. The device's owner decides that one install by hand; no setting is
changed. The approval is logged as a manual step in the record and is **not**
evidence about PI-1, which stays open. If the owner declines, glass-to-glass
is recorded as not collected; the host segment (D9-5) is unaffected.

## 5. What is measured

Every row runs on both candidates. Raw data is kept; summaries are
p50/p95/p99 where a distribution exists. Paths are under
`evidence/d09/<candidate>/`.

| id | area | measure | method | raw artefact |
|---|---|---|---|---|
| D9-1 | enumeration | listed in Display Settings (R-14); adapter/monitor names; mode source (EDID or callbacks); time from the adapter's PnP enable to its appearance in `QueryDisplayConfig`; physical monitor's arrangement before/after | scripted enable + poll, both candidates the same way; screenshots | `D9-1/enum.csv`, `D9-1/pnp-diff.txt`, `D9-1/*.png` |
| D9-2 | geometry | every BE-12 option of D3 and the Pixel, as reported (W×H) and transposed: accepted or rejected; orientation and scaling Windows applies; time to apply; reload or reinstall needed | the candidate's mode mechanism | `D9-2/modes.csv` |
| D9-3 | acquisition path | every step from composition to H0; pointer in the frame or separate; source pixel format; frames delivered on a static desktop; behaviour on UAC, lock screen, Ctrl+Alt+Del | code-path record + observation | `D9-3/path.md`, `D9-3/observations.csv` |
| D9-4 | frame rate | frames reaching H0 per second, per workload and mode; refresh rate Windows reports for the monitor | H0 counter; PresentMon on the workload | `D9-4/<run>.csv` |
| D9-5 | latency | **host segment** (primary): workload present → H0 for the same frame. **Glass-to-glass** (secondary): counter on the virtual monitor vs the same counter on W-5, filmed together | frame identity from the counter drawn in the frame, read by a few-pixel readback **in latency runs only**; PresentMon + H0 QPC. Glass-to-glass is relative to W-5 — its own display latency is not removed, identically for both | `D9-5/<run>-host.csv`, `D9-5/<run>-g2g.csv`, footage reference |
| D9-6 | CPU/GPU | CPU per process (dwm, WUDFHost, capture process); GPU engine utilisation; per workload — **overhead runs, no readback** | WPR capture, WPA export | `D9-6/<run>.etl`, `D9-6/<run>-summary.csv` |
| D9-7 | copies/conversion | number, size and format of GPU copies and conversions from composition to H0; memory bandwidth estimate — confirms or corrects F-4. Each row labelled **measured** (trace) or **inferred** (code/docs) | GPU trace + code path | `D9-7/copies.csv` |
| D9-8 | reconnect/removal | ×10 PnP disable/enable of the candidate's adapter — the same trigger for both: times, window relocation, arrangement restored or not. Also: capture-process kill/restart, sleep/resume, user switch; DDA access-lost recovery (M1-A). M1-B's monitor-level departure/arrival may run too, labelled not comparable. Unplugging the phone affects only the fixture | scripted cycles + observation | `D9-8/cycles.csv` |
| D9-9 | complexity/maintenance | prototype delta (files, lines); components needing signing; toolchain; upstream changes M1-A needed — **whether VDD could stay unmodified**; what M1-B's handoff to H0 required; M1-B's render-adapter pinning delta (W-4) | repository record | `D9-9/complexity.md` |

## 6. Workloads — identical for both

All three are harness programs under `harness/d09/`, so a rerun draws the
same pixels. Each run lasts **60 s**; every sample is kept, none discarded.
Each one is pinned to the W-4 adapter in Windows' graphics settings, and
that setting is recorded in `baseline/gpu.txt`.

| # | workload | exercises |
|---|---|---|
| L1 | static desktop | idle delivery, D9-3/D9-6 |
| L2 | a stored text document scrolled by script at a fixed rate, the rate recorded | typical desktop change, D9-4..D9-6 |
| L3 | full-screen 60 fps animation drawing a frame counter (also D9-5's reference on W-5) | sustained rate and latency, D9-4..D9-6 |

## 7. Procedure

| step | action |
|---|---|
| 1 | Image W-D09 (§2); capture `baseline/`; record boot configuration; take the image |
| 2 | Install M1-A; D9-1; D9-2 for both devices' options |
| 3 | On D3 over USB, at native and at the next-lower BE-12 option: L1–L3 as **overhead runs** (D9-4, D9-6, D9-7), then L2–L3 as **latency runs** (D9-5); **3 repetitions** of each; D9-3 alongside |
| 4 | D9-8 cycles; D9-9 |
| 5 | Restore the image; repeat W-2's capture; steps 2–4 for M1-B |
| 6 | Write the records; no verdict |

## 8. Records and where results go

| artefact | location |
|---|---|
| execution record, M1-A | `validation/VR-003-d09-m1a.md` |
| execution record, M1-B | `validation/VR-004-d09-m1b.md` |
| host baseline | `validation/evidence/d09/baseline/` |
| raw data | `validation/evidence/d09/<candidate>/D9-n/` (§5) |
| prototype and workload source | `validation/harness/d09/`, commit named in each VR |
| side-by-side D9-1..D9-9 summary | `validation/README.md` findings |
| D-09 decision | ADR §2 → §1 — **by the product owner, after the records exist** |

## 9. Gated — not decided here

| item | stays with |
|---|---|
| the D-09 choice itself | product owner, on this evidence |
| transport and codec (the fixture's are not choices) | Q-03, Q-05 |
| M6/M7/M8 and SRS N-04..N-06 | the validation sweep, with the real pipeline |
| renderer APK content, applying resolutions (R-15 apply half) | D-09 |
| production signing, driver distribution | EV certificate (D-01, C1) |
| install without a manual step | PI-1 (R-08) |

## 10. Readiness

| prerequisite | state | missing | action |
|---|---|---|---|
| W-1..W-7 host | **not ready** | hardware approved (F-8); the fresh D-09 installation does not exist yet | follow `W-D09-host-prep.md` (approvals A-1..A-5 pending) |
| W-8 camera | optional — none | — | if one is provided, record its frame rate; otherwise glass-to-glass is not collected |
| B-1 build machine | **not ready** | WDK | install WDK 10.0.26100 (VS 2022 build 26100.6584) + Spectre-mitigated libraries on the separate build environment |
| B-2 test certificate | **not ready** | not generated | generate once B-1 is ready |
| prototypes, workloads, fixture | **not ready** | not written | write under `harness/d09/` once the host exists |
| devices | ready | — | D3 over USB (primary); Pixel options from F-6 |
| procedure, artefacts, gating | ready | — | this document |
