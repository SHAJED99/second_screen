---
updated: 2026-09-21
status: sweep in progress — P1.1 complete, clean-host work not started
---

# Hardware validation — index and findings register

Plan: `project/docs/validation-plan.md`. Decisions: `project/docs/ADR.md`.
This file is the running register of what is **confirmed**.

| record | scope | host | outcome |
|---|---|---|---|
| `2026-09-21-environment.md` | environment inventory | W-DIRTY | setup only |
| `VR-001-phase0-p13.md` | Phase 0 + P1.3 read-only WCID probe | W-DIRTY | PASS |
| `VR-002-p11-aoa-enumeration.md` | P1.1 AOA enumeration | W-DIRTY | PARTIAL — see below |
| `VP-001-clean-host-v1-v2.md` | V1 / V2a / V2b procedure | W-CLEAN | **not executed** |
| `D-09-current-host-change-matrix.md` | can VP-002 run on the daily installation? before-state, change/rollback matrix, route comparison | W-DEV | read-only analysis; no change executed |
| `W-D09-host-prep.md` | fresh D-09 installation on the approved PC + `harness/d09/capture-baseline.ps1` | W-D09 | runbook; nothing installed — approvals A-1..A-5 pending |
| `VP-002-d09-mode1-gate.md` | D-09 measurement gate — M1-A (VDD + DDA) vs M1-B (own IddCx + swapchain) | W-D09 (fresh Windows 10 22H2 or 11 install, no other indirect display) | **not executed, not ready** — D-09 installation, WDK, test certificate and prototypes missing; camera optional (VP-002 §10) |

## Confirmed findings

Each is backed by captured evidence, on **D3 only** (Xiaomi Redmi 10 2022,
Android 13). None is a general claim about Android.

| # | finding | evidence |
|---|---|---|
| **CF-1** | **AOAv2 is confirmed on D3.** `GET_PROTOCOL` returned version `2` — the version that carries HID | VR-002 §5.1 |
| **CF-2** | **`18D1:2D01` is the accessory+ADB PID**, used exactly as the AOA specification assigns it | VR-002 §5.3–5.4 |
| **CF-3** | **The accessory interface does not advertise `MS_COMP_WINUSB`.** `MI_00` reports `MS_COMP_MTP`; only the ADB interface `MI_01` reports `MS_COMP_WINUSB` | VR-002 §5.4, VR-001 §6 |
| **CF-4** | **A signed WinUSB INF remains required** for the accessory interface. WCID does not supply it | follows from CF-3 |
| **CF-5** | **AOA accessory ownership is exclusive** and can be held by another application. Every AOA request returned success while Android kept `current_accessory` = spacedesk | VR-002 §5.3, F3 |
| **CF-6** | The device supports MS OS descriptors v1.0, vendor code `0x01` | VR-001 §6, `osvc = [0x01 0x01]` |

### Correction, retained

VR-001 described D3 as being in **"normal MTP + ADB mode"**. That was **wrong**.
The device was in **accessory mode throughout**. The error came from reading
`MS_COMP_MTP` on `MI_00` as evidence of MTP mode, when that interface is an
accessory interface reporting an MTP compatible ID. Corrected in VR-002 F1;
the original wording is kept in VR-001 so the mistake stays visible.

## Product issues observed during implementation

Not validation-plan results — seen while building, recorded so they are not
lost. Evidence on D3 only.

| id | issue | requirement | evidence | status |
|---|---|---|---|---|
| **PI-1** | **Google Play Protect holds an adb install for a user decision.** Repeated installs of the (non-Play) test APK raised `PlayProtectDialogsActivity` on D3; the install waits for a tap and BE-11's bounded runner reports failure after 5 min. Earlier installs the same day went through in ~5 s | **R-08** — "user reaches Mode 1 with no manual APK install" | 2026-09-22, BE-11 hardware test, twice; `dumpsys window` focus = `com.android.vending/...PlayProtectDialogsActivity`; package not installed afterwards | **OPEN** — validation/product issue. Play Protect settings were not changed and the BE-11 test was not weakened. Revisit when the renderer APK (D-09) and its signing/distribution are specified |

## Proposed, not accepted

| id | proposal | status |
|---|---|---|
| **P-CAP-1** | Add `OWNED_BY_OTHER` as a capability/reason value for `aoa` under **ADR D-05** — the probe must distinguish *another application holds the accessory session* from *no host driver* and from *unsupported* | **PROPOSED.** Arises from CF-5. **The accepted ADR is not amended.** To be considered when the connection manager is specified, and only after CF-5 is seen on more than one device |

Rationale for holding it: CF-5 is confirmed on one device, in one contaminated
environment, with one competitor installed. That is enough to propose a state,
not enough to change an accepted decision.

## Open per the plan

| item | status |
|---|---|
| V1, V2a | **BLOCKED** — no clean Windows 11 host |
| V2b | **BLOCKED** — no EV certificate (ADR D-01 requirement, not procured) |
| P1.1c genuine mode transition | **NOT APPROVED** — would require stopping spacedesk |
| P1.2, P1.4, V3–V6 | not approved |
| G1 UHID T1–T9 | not approved |
| D1, D2, D4 devices | not available |
