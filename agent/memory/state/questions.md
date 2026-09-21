---
updated: 2026-09-22
---

# Open questions

Research is **closed** (`project/docs/research/README.md`). Six architecture
decisions were made on 2026-09-21 and are recorded in `project/docs/ADR.md`.
What remains is listed below - none of it is a research question.

## Decided 2026-09-21

| id | was | outcome |
|---|---|---|
| Q-02 | Flutter or native Windows shell? | **ADR D-08** - Flutter for UI, native for all OS-level work |
| Q-04 | Is ADB/USB debugging required? | **ADR D-03/D-05** - surfaced as a runtime capability; AOA needs none |
| Q-06 | Open or closed source? | **ADR D-01** - closed-source, proprietary |
| Q-07 | Mode 2 injection path? | **ADR D-07** - both UHID and AOA |
| Q-08 | Real UHID support floor? | **ADR D-05** - no list; probed at runtime, validated on hardware |
| Q-09 | Is an Android app required? | **ADR D-06** - yes, auto-installed over ADB |
| Q-10 | Headless Mode 2? | answered yes, but **D-06/D-07** make it moot as a design |
| Q-11 | Reboot/reconnect model | modelled; accepted as **ADR C6** |
| Q-12 | Headless Mode 1 rendering? | **ADR D-06** - struck as primary; APK instead |
| Q-13 | AOA on Windows? | kept via **D-07**; the WinUSB INF is in the D-01 signing plan; validate V1-V6 |
| Q-14 | Connection state model | adopted as the **ADR §5** contract |

## Open

| id | item | kind | blocks | resolved by |
|---|---|---|---|---|
| D-09 | Mode 1 frame path: adopt VDD (DDA) or build our own IddCx driver (swapchain) | decision | R-19, display layer build | partly M8, partly appetite for driver maintenance |
| D-10 | Input capture: user-process hooks or a SYSTEM service | decision | R-20, elevated-window coverage | deferrable to implementation; decide before Mode 2 is called complete |
| Q-03 | Transport per mode | measurement-gated | R-21, N-01/02/03/05/07/08 | hardware sweep M1, M2, M3, M5, M9 |
| Q-05 | Codec and frame pipeline | measurement-gated | R-22, N-04/05/06 | hardware sweep M6, M7, M8 |
| HW | The validation sweep itself | execution | all non-functional rows | `project/docs/validation-plan.md`; needs devices + a clean Windows image |

Nothing here is a research question. No new ones will be opened without a new
blocking technical finding.

## ADB-BIN — resolved 2026-09-22

Closed by the product owner. Platform-Tools **36.0.0** pinned in
`project/packaging/adb/platform-tools.lock.json`, fetched and checksum-verified
by `fetch-adb.ps1`, never committed; the Apache-2.0 notice installs beside the
executable. Full write-up: `project/packaging/README.md`.

BE-01, BE-02, BE-03, BE-04, BE-05, BE-06, BE-10 and BE-11 are unblocked on the
adb question. BE-01's done-when still wants an attached device, which remains
part of the HW sweep.
