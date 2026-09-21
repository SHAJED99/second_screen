---
updated: 2026-09-21
status: closed
---

# Research — closed evidence

Closed 2026-09-21. **No new research questions.** These documents are
evidence, not decisions; decisions live in `project/docs/ADR.md`.

| doc | question | verdict |
|---|---|---|
| `mode1-display.md` | Q-01 | Mode 1 requires a display driver; IddCx is the only sane route |
| `mode2-input.md` | Q-01 | only a real HID path meets BRD §7; accessibility injection disqualified |
| `q06-licensing.md` | Q-06 | every component we *need* is MIT/Apache; GPL only buys shortcuts |
| `q07-android-input.md` | Q-07 | narrowed to UHID, AOA, or both |
| `q08-uhid-compatibility.md` | Q-08 | **no version floor exists** — it is OEM SELinux policy |
| `q08-scope-checklist.md` | Q-08 | blocked on product scope; 11-item checklist |
| `q09-android-client.md` | Q-09 | only Mode 1 rendering and tablet UI need an app |
| `q10-headless-mode2.md` | Q-10 | **answered** — headless Mode 2 ships today in scrcpy |
| `q11-reboot-reconnect.md` | Q-11 | one broken transition: Android reboot on Wi-Fi |
| `q12-mode1-rendering.md` | Q-12 | R3 inferred, not proven; R2 sidesteps it |
| `q13-aoa-on-windows.md` | Q-13 | AOA is reboot-immune but not shippable on Windows as-is |
| `q14-connection-state-model.md` | Q-14 | five orthogonal axes, derived mode availability |

## Document layers

| layer | file | role |
|---|---|---|
| intent | `BRD.md` | product intent — source of truth, unchanged |
| requirements | `PRD.md` | what we are building and for whom |
| evidence | `research/` | closed; feeds the ADR |
| decisions | `ADR.md` | architecture, and the decisions it waits on |
| validation | `validation-plan.md` | the one hardware sweep |
| implementation | `SRS.md` | **empty by design** until the sweep produces numbers |
