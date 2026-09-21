---
updated: 2026-09-21
status: analysis
question: Q-12
---

# Q-12 — what Android-side software does Mode 1 actually need?

Mode 1 needs *something* on the device to decode and present frames. Mode 2
needed nothing (Q-10). This asks whether Mode 1 can be equally thin.

Chain in scope: Windows virtual display → frames → transport → **Android
presents fullscreen**. Only the last box is in question here.

## The candidates

| # | mechanism | APK | evidence level |
|---|---|---|---|
| R1 | our own APK with `SurfaceView` + `MediaCodec` | yes | **proven** — the ordinary Android way |
| R2 | APK, but `adb install`-ed by the Windows app | yes, invisibly | **proven** — same as R1, different delivery |
| R3 | pushed `app_process` binary using `SurfaceControl` + `MediaCodec` | **no** | **inferred** — see below |
| R4 | existing third-party client (Moonlight) | theirs | **proven**, but not ours |
| R5 | browser — WebRTC/WebSocket to a fullscreen page | no | **proven tech**, weak fit |
| R6 | Android as a USB display gadget (DisplayLink-style) | n/a | **not viable** — Android is not a USB display sink |

## R3 — the interesting one, and what is actually known

| claim | status |
|---|---|
| `app_process` can run our Java as shell UID | **proven** — scrcpy does exactly this |
| `MediaCodec` works from such a process | **proven** — scrcpy *encodes* from it |
| shell UID can reach SurfaceFlinger over Binder | **documented** — `shell` has `surfaceflinger_service:service_manager find` |
| `SurfaceControl` is a handle to an on-screen layer managed by the compositor | **documented** — AOSP graphics docs |
| shell-started processes drive `SurfaceControl`/`DisplayControl` by reflection | **demonstrated** in the wild for *display control* (e.g. DisplayToggle), not for presenting video |
| a shell process can create a **visible fullscreen layer above the UI** and present decoded frames into it | **inferred only** — no shipping example found |

So R3 is a reasonable inference from four proven parts, with the final
composition step unproven. That is precisely the shape of thing that must be
validated on hardware rather than argued about.

Additional unknowns for R3, all hardware-answerable:

| # | unknown |
|---|---|
| U1 | Z-order above the launcher, keyguard and system UI |
| U2 | behaviour on rotation and on screen-off/on |
| U3 | whether the layer survives the device's own window transitions |
| U4 | HDCP / secure-layer interactions |
| U5 | OEM compositor divergence — the same class of risk as Q-08's UHID policy |

**U5 matters more than the rest.** R3's appeal is avoiding an APK; if it works
on Pixel and fails on Samsung, it buys nothing, because we would ship the APK
anyway as the fallback — and then maintain both.

## R4 and R5, briefly

| | R4 Moonlight | R5 browser |
|---|---|---|
| install | user installs a third-party app | none |
| licence | GPL-3 — reference only if TabBridge is closed (Q-06) | n/a |
| protocol | we must speak Sunshine's protocol | ours |
| latency | good | worst of the set — extra encode/transport layers |
| fullscreen, keep-awake, no chrome | good | browser-dependent, unreliable |
| branding / UX control | none | poor |
| verdict | a shortcut to a demo, not a product | not credible for a second monitor |

R5 is listed for completeness. Sustained fullscreen video in a browser with
screen-timeout suppression is not something to build a monitor on.

## R2 — the option that dissolves the question

R2 deserves more weight than it first appears. If the Windows app pushes and
installs the APK over the already-present ADB channel, then:

- the user installs nothing by hand
- there is no Play Store dependency
- Q-09's "zero-install" advantage largely survives
- and we keep a normal, supportable rendering path

The residual cost is an `adb install` (visible, revocable) and an APK to
maintain. Against R3's unproven composition step and OEM risk, that is a
modest price.

## Separation of evidence

| level | items |
|---|---|
| **proven** | R1, R2, R4; `app_process` + `MediaCodec` as building blocks |
| **documented** | shell → SurfaceFlinger binder access; `SurfaceControl` semantics |
| **inferred** | R3 end to end |
| **needs device validation** | R3's U1–U5; and whether R2's silent install is acceptable on target OEMs |

## Consequence for Q-09

| if R3 validates | if R3 fails |
|---|---|
| Option B covers **both** modes; no APK anywhere | Option B stays Mode-2-only |
| Option C becomes "B + optional status app" | Option C collapses into A — the APK must host the renderer |

**No new question is opened.** Q-12 stays open and is answered by the same
device sweep as Q-08 and Q-10, with R3's U1–U5 added as checks. It is one
hardware session, not three.
