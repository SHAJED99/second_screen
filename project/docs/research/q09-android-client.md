---
updated: 2026-09-21
status: analysis
question: Q-09
---

# Q-09 — is an Android client app actually required?

BRD §10 assumes one. That assumption predates knowing the injection path. No
option selected here.

## Responsibility audit — who can actually do each job

| responsibility | Windows / ADB / HID alone | needs an Android app |
|---|---|---|
| device discovery | ✅ adb + mDNS | |
| pairing / authorisation | ✅ adb pair, on-device prompt | |
| **Mode 2 input injection** | ✅ UHID or AOA | |
| real system pointer | ✅ HID does it | |
| keyboard incl. modifiers | ✅ HID | |
| reading device resolution / density | ✅ `adb shell wm size` | |
| keep screen awake | ✅ `adb shell svc power stayon` | |
| connection status shown to the user | ✅ on the Windows side | only if wanted on the tablet |
| enabling Developer Options | ❌ user does it in Settings | ❌ an app cannot grant this either |
| **Mode 1 — rendering the desktop** | ❓ see below | ✅ under the obvious design |
| push notifications on the tablet | | ✅ |
| on-device disconnect button | | ✅ |
| auto-start after reboot | ❌ adb state is lost | ⚠️ partially — app can run, but shell access is not restored |

**Only two jobs genuinely require an app: Mode 1 rendering, and tablet-side UI.
Everything Mode 2 needs is already covered without one.**

### The open technical question underneath this

Mode 1 needs *something* on the device to decode and draw. The obvious answer
is an installed APK with a `SurfaceView`. But scrcpy already proves that a
**shell-UID process started via `app_process`** can drive `MediaCodec` and
`SurfaceControl` without any APK installed — it does exactly that in reverse
(encode and capture). Whether the same mechanism can *decode and present* a
full-screen layer is **unverified**, and it decides whether Option B covers one
mode or both. Logged as Q-10.

## The three options

### Option A — Windows app + full Android client

| factor | assessment |
|---|---|
| installation | user installs an APK (Play Store or sideload) |
| pairing | in-app, friendliest flow |
| permissions | app can deep-link to Developer Options, still cannot grant |
| USB / wireless | both |
| background | foreground service, reliable |
| reconnection | app can initiate — the only option where the *device* can reconnect |
| after reboot | app auto-starts; **shell/ADB access still does not** |
| security | an installed app is a clear, auditable trust boundary |
| UX | best on-device experience; matches BRD §10 |
| maintenance | a second full codebase, Play Store obligations, fragmentation testing |
| version compat | we control the floor |

### Option B — no permanent Android app

| factor | assessment |
|---|---|
| installation | **nothing to install** |
| pairing | adb pairing via Developer Options |
| permissions | Developer Options only |
| USB / wireless | both (AOA is USB-only) |
| background | a pushed shell process, alive while connected |
| reconnection | **Windows-initiated only** — the tablet cannot call home |
| after reboot | nothing persists; Windows must re-establish |
| security | arguably better — no resident app, no app permissions; but debugging stays enabled |
| UX | magical for Mode 2; **no status, no disconnect button on the device** |
| maintenance | far less: one shippable app, no store |
| version compat | bounded by Q-08's OEM-policy problem |

### Option C — minimal helper app

| factor | assessment |
|---|---|
| installation | small APK, or pushed by the Windows app via `adb install` |
| pairing | in-app QR/code flow, easier than raw adb |
| permissions | can guide and deep-link the user |
| USB / wireless | both |
| background | light foreground service for status only |
| reconnection | can assist discovery; injection still via UHID/AOA |
| after reboot | app returns; shell access still needs re-establishing |
| security | small surface, clear boundary |
| UX | status + disconnect present, onboarding guided |
| maintenance | modest — no heavy rendering path unless Mode 1 lives here |
| version compat | we control the app; UHID floor still applies |

## Comparison

| | A full client | B no app | C helper |
|---|---|---|---|
| Mode 2 works | ✅ | ✅ | ✅ |
| Mode 1 works | ✅ | ❓ Q-10 | ✅ if rendering lives here |
| zero-install | ❌ | ✅ | ⚠️ if pushed by ADB, near-zero |
| device-initiated reconnect | ✅ | ❌ | ⚠️ |
| on-device status / disconnect (BRD §10) | ✅ | ❌ | ✅ |
| survives reboot unaided | ❌ | ❌ | ❌ |
| build + maintenance cost | high | lowest | low |

**Nothing survives reboot unaided.** ADB/shell access is lost on every reboot
regardless of option — an app cannot restore its own shell privileges. This is
a product-level constraint, not something an option choice fixes, and it
belongs in the onboarding story.

## Observation worth carrying forward

Option C is not a compromise between A and B — it is A minus the rendering
path, *if* Q-10 resolves favourably. If the pushed-process route can render,
Option C becomes "B plus a status screen", which is cheap. If it cannot, C
collapses into A, because the APK must host the renderer anyway.

So **Q-10 is the hinge**, and it is answerable with a spike rather than a
judgement call.
