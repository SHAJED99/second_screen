---
updated: 2026-09-22
status: procedure — NOT EXECUTED, awaiting a clean Windows 11 host
covers: ADR D-09 (R-14, R-19) · feeds validation-plan M6, M7, M8
host class required: W-D09 (below)
---

# VP-002 — the D-09 Mode 1 measurement gate

D-09 chooses between the two live Mode 1 candidates (ADR §3). This procedure
produces the evidence for that choice. **It decides nothing**, sets no
pass/fail thresholds and adds no candidate. Numbers are recorded as measured;
the decision, and any targets for N-04..N-06, are written afterwards.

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
| F-8 | The development host is Windows 10 with **spacedesk's Graphics Adapter** (another indirect display) installed — it cannot host this gate | `2026-09-21-environment.md` E1, E5 |

## 2. Environment and signing prerequisites

| # | requirement | why |
|---|---|---|
| W-1 | **Windows 11 x64**, freshly imaged; edition and full build number recorded | the plan's Windows target; IddCx behaviour is build-dependent, so the build is part of every result |
| W-2 | **No other indirect display driver** — no spacedesk, Duet, Parsec VDD, earlier VDD, or leftover sample driver | a second IDD contaminates enumeration, mode lists and timing (F-8) |
| W-3 | Snapshot/disk image taken before the first install; **restored between candidates** | M1-A and M1-B must start from the same baseline |
| W-4 | One physical GPU with its vendor WDDM driver; GPU model and driver version recorded | DDA and IddCx both depend on the adapter; results are per-GPU |
| W-5 | One physical monitor attached, as a user would have | enumeration and arrangement are observed alongside a real display |
| W-6 | The pinned adb (ADB-BIN 36.0.0) only; no OEM USB packages, no Zadig | the fixture needs a device link. **W-D09 is not W-CLEAN afterwards** — restore before any Q-13 V1 use |
| W-7 | Build machine (may be W-DEV): Visual Studio + WDK matching the sample; outputs copied to W-D09 | building is not measured; running is |
| S-1 | **M1-B signing:** a self-built driver is test-signed. W-D09 runs with test-signing enabled, which needs Secure Boot off | validation only — test-signing is not shippable (F-5) |
| S-2 | **M1-A signing:** VDD's upstream signed release, installed as shipped; version and hash recorded. Whether it installs without test-signing is **observed**, not assumed | A2 means adopting the upstream artefact |
| S-3 | Both candidates run under the **same** boot configuration (S-1's); Secure Boot, test-signing and Memory Integrity states recorded with every result | the comparison must not differ by environment |
| S-4 | The EV certificate is **not** needed for the gate — only for shipping | keeps the gate independent of procurement |

## 3. Prototype scope — throwaway, outside the product

Both prototypes live under `project/docs/validation/harness/d09/`, are never
linked into the app, and are deleted or archived after the gate. Production
code, contracts and dependencies are untouched.

| part | M1-A | M1-B |
|---|---|---|
| display | upstream VDD release | IndirectDisplay sample, minimal delta only |
| mode list | VDD's own configuration mechanism | the sample's monitor-mode callbacks |
| frame source | DDA (`IDXGIOutputDuplication`) on the VDD output, in a capture process | swapchain frames in the driver, handed to a capture process |
| **handoff point H0** | a GPU texture in the capture process, ready for an encoder | same |
| after H0 | the **fixture** — identical for both | same |

H0 is where the two candidates stop differing. Everything before it is
D-09's; everything after it is the fixture.

**The fixture** (encode → transport → decode → present) exists only to
measure glass-to-glass latency. It is the same binary for both candidates and
its composition is recorded, but it **is not a Q-03 or Q-05 choice**. The
Android side is a measurement decoder, not the renderer APK (whose content is
D-09-gated). Installing it may raise Play Protect (PI-1): approve on the test
device by hand; change no settings.

## 4. What is measured

Every row runs on both candidates, at each resolution under test, with the
workloads in §5. Raw data is kept; summaries are p50/p95/p99 where a
distribution exists.

| id | area | measure | method | artefact |
|---|---|---|---|---|
| D9-1 | enumeration | monitor appears in Display Settings (R-14); adapter/monitor names; EDID or mode source; time from monitor arrival to Windows listing; effect on the physical monitor's arrangement | Settings + `Get-PnpDevice`/`pnputil` capture before/after; QPC timestamps | screenshots, PnP diffs |
| D9-2 | geometry | for each BE-12 option of D3 and the Pixel: accepted or rejected; orientation Windows applies; scaling Windows chooses; time to apply; whether a change needs a driver reload or reinstall | apply each option through the candidate's mode mechanism | mode matrix CSV |
| D9-3 | acquisition path | every step from composition to H0; whether the pointer is in the frame or separate; pixel format at H0; frames delivered on a static desktop; behaviour on UAC, lock screen and Ctrl+Alt+Del | code-path record + observation | path diagram, observations |
| D9-4 | frame rate | frames reaching H0 per second, per workload and mode; refresh rate Windows reports for the monitor | H0 frame counter; PresentMon on the workload | CSV |
| D9-5 | latency | **host segment**: workload present → frame at H0 (primary D-09 evidence). **Glass-to-glass**: frame counter on the virtual monitor → Android panel, through the fixture (M8) | QPC-correlated PresentMon + H0 timestamps; camera filming the Android panel beside a reference clock, frames counted | CSV, footage, counts |
| D9-6 | CPU/GPU | CPU per process (dwm, the driver host, capture process); GPU engine utilisation; per workload | WPR capture, WPA analysis | ETL + summary |
| D9-7 | copies/conversion | number, size and format of GPU copies and conversions between composition and H0; estimated memory bandwidth — confirms or corrects F-4 | GPU trace + code path | table |
| D9-8 | reconnect/removal | monitor departure/arrival ×10 (device unplug/replug): times, window relocation, arrangement restored or not; capture-process kill and restart; sleep/resume; user switch; DDA access-lost recovery (M1-A) | scripted cycles + observation | cycle log |
| D9-9 | complexity/maintenance | prototype delta (files, lines); components needing signing; toolchain; upstream changes M1-A needed, if any — **whether VDD could stay unmodified**; what the handoff to H0 required in M1-B | repository record | table |

## 5. Workloads — identical for both

| # | workload | exercises |
|---|---|---|
| L1 | static desktop, 60 s | idle delivery, D9-3/D9-6 |
| L2 | scrolling text document at a fixed rate | typical desktop change, D9-4/D9-5 |
| L3 | full-screen 60 fps frame-counter animation | sustained rate and latency, D9-4/D9-5 |

## 6. Procedure

| step | action |
|---|---|
| 1 | Image W-D09 (W-1..W-6); record host, GPU, build, boot configuration; snapshot |
| 2 | Install M1-A; record D9-1; run D9-2 for both devices' options |
| 3 | At native and one lower BE-12 mode: L1–L3, collecting D9-3..D9-7; ≥3 repetitions each |
| 4 | Run D9-8 cycles; record D9-9 |
| 5 | Restore the snapshot; repeat steps 2–4 for M1-B |
| 6 | Write the records; no verdict |

## 7. Artefacts and where results go

| artefact | location |
|---|---|
| execution record per candidate | `validation/VR-00x-d09-<candidate>.md` |
| raw data (CSV, ETL, footage counts, PnP diffs, screenshots) | `validation/evidence/d09/<candidate>/` |
| prototype source, tagged | `validation/harness/d09/` |
| side-by-side summary of D9-1..D9-9 | `validation/README.md` findings |
| D-09 decision | ADR §2 → §1 — **by the product owner, after the records exist** |
| M6/M7/M8 per candidate | SRS N-04..N-06 — only once D-09 is decided |

## 8. Gated — not decided here

| item | stays with |
|---|---|
| the D-09 choice itself | product owner, on this evidence |
| transport and codec (the fixture's are not choices) | Q-03, Q-05 |
| renderer APK content, applying resolutions (R-15 apply half) | D-09 |
| production signing, INF/driver distribution | EV certificate (D-01, C1) |
| install without a manual step | PI-1 (R-08) |

## 9. Blocking execution today

| # | blocker |
|---|---|
| B-1 | no Windows 11 host free of other indirect display drivers (F-8) |
| B-2 | a GPU-equipped W-D09 machine and a camera capable of counting frames for D9-5 glass-to-glass |
