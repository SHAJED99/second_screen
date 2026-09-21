---
updated: 2026-09-21
status: analysis
question: Q-07
---

# Q-07 — Android input injection, compared

Analysis only. No approach selected — an unresolved trade-off remains, named
at the bottom.

The BRD bar (§7): Android keeps its **own UI**, gets a **real pointer**, and
needs **no remote-control window**. That bar, not raw capability, decides this.

## Why this is hard at all

`INJECT_EVENTS` is a signature-level permission granted only to system-signed
apps. A third-party app cannot have it, on any Android version, rooted or not.
Every approach below is a way around that one wall: **borrow shell UID**
(ADB/scrcpy/Shizuku) or **impersonate hardware** (UHID/AOA).

## The comparison

| | **SDK (shell UID)** | **UHID** | **AOA (OTG)** | **Shizuku** | **Accessibility** | **Root** |
|---|---|---|---|---|---|---|
| mechanism | `injectInputEvent` via app_process as shell | kernel `/dev/uhid` → virtual HID device | USB HID at protocol level | app_process service, shell UID | `dispatchGesture` | `su` |
| USB required | no | no | **yes, always** | no | no | no |
| Wi-Fi capable | yes | yes | **no** | yes | yes | yes |
| initial setup | USB debugging on | USB debugging on | **none** — plug in | install Shizuku + start it | grant accessibility | root device |
| cable ever needed | **no** (Android 11+ wireless debugging) | **no** (same) | yes | **no** (Android 11+) | no | no |
| survives reboot | re-auth is persistent per host key | same | n/a | **no** — restart each boot (except rooted, or Android 13+ trusted Wi-Fi) | yes | yes |
| root required | no | no | no | no | no | **yes** |
| Android version | 5.0+ | **old versions fail on permissions** — treat as ~11+, verify per device | broad | 11+ for cable-free start | broad | any |
| **real system cursor** | **no** — API-level absolute coords | **yes** | **yes** | depends on API used | **no** | yes |
| mouse movement | yes (absolute) | yes (relative, native) | yes (relative, native) | yes | simulated only | yes |
| clicks L/R/M | yes | yes | yes | yes | tap only; no right/middle | yes |
| scroll | yes | yes | yes | yes | coarse gesture | yes |
| drag | yes | yes | yes | yes | yes, imprecise | yes |
| keyboard | ASCII-limited | **full, with layout + modifiers** | full | yes | very limited | yes |
| background operation | yes | yes | yes | yes, while service alive | yes | yes |
| needs an Android app | **no** | **no** | **no** | **yes** | **yes** | yes |
| works while mirroring | yes | yes | ⚠️ on Windows, may be OTG-only | yes | yes | yes |
| security posture | debugging exposed on LAN | same | none — no debugging needed | broad shell grant to an app | intrusive permission, user-visible | full compromise |
| **meets BRD §7** | ❌ no real pointer | ✅ | ✅ | ⚠️ if it drives UHID | ❌ disqualified | ✅ but unacceptable |

## Reading the matrix

**Accessibility Service is disqualified, not a fallback.** It cannot produce a
system cursor at all. It simulates gestures, so "move the mouse and watch the
Android pointer track it" is unachievable. It also has no right-click concept.
Any design that lists it as a degraded mode is deferring a failure.

**SDK mode fails the same test for a subtler reason.** It injects at the API
level with absolute coordinates — taps land, but there is no pointer following
the mouse. It is how scrcpy works inside its own window, which is exactly the
experience BRD §7 rejects.

**That leaves UHID and AOA**, because only a real HID device makes Android
render its own pointer and handle a physical keyboard layout properly.

**Root is capable and off the table** — it cannot be asked of the target user.

## A correction to the earlier Q-01 note

I previously wrote that every wireless path needs USB debugging over a cable at
least once. That is **wrong for Android 11+**: Wireless debugging pairs
entirely on-device via *Developer options → Wireless debugging → Pair with
pairing code*, with no cable in the flow. Cable-free setup is available on
Android 11+ for SDK, UHID and Shizuku alike.

The real onboarding cost is not the cable — it is **enabling Developer Options
at all**, plus, for Shizuku, **restarting it after every reboot**.

## Shizuku, specifically

Shizuku is Apache-2.0 and is the mechanism behind the Input Leaf client. It is
a *delivery* mechanism for shell UID, not a distinct injection capability — so
its ceiling is whatever it drives (UHID, ideally). Its costs are real: a second
app to install, and on non-rooted devices a **manual restart after every
reboot** (the documented exception being Android 13+ with a trusted Wi-Fi
network). For a product meant to feel like a natural extension of the PC, "run
this other app again every time you reboot" is a significant UX tax.

## Viable architectural options

| # | option | transport | setup cost | pointer | notes |
|---|---|---|---|---|---|
| **O1** | UHID over ADB | Wi-Fi or USB | Developer Options once | real | best all-round; Android version floor unverified |
| **O2** | AOA over USB | USB only | **none** | real | zero-setup, but kills the wireless promise |
| **O3** | **O1 + O2**, chosen by transport | both | none on USB, DevOpts on Wi-Fi | real | most robust; two input paths to build and test |
| **O4** | Shizuku → UHID via our own app | Wi-Fi or USB | Shizuku + restart each boot | real | only compelling if the app is needed anyway |

O3 is the strongest on capability and the most expensive to build. O2 alone
contradicts BRD §15's Wi-Fi ambition. O1 alone forfeits the one genuinely
zero-setup path.

## The unresolved trade-off — why no selection yet

Two things must be settled first, and neither is answerable from documentation:

1. **The UHID Android version floor.** scrcpy's own docs say only that UHID
   "may not work on old Android versions due to permission errors." If the real
   floor is Android 11+, O1 excludes a meaningful share of tablets and O3
   stops being optional. **This needs measurement on real devices**, and it
   depends on which devices we intend to support — which nobody has stated.

2. **Does Mode 2 need an Android app at all?** UHID and AOA both work with *no
   app installed*. The BRD assumes an Android client (§10), but that assumption
   was made before the injection path was known. If Mode 1 needs a client
   anyway, this is moot; if Mode 1 could also be served differently, "no app on
   the device for Mode 2" is a materially better product.

Both are recorded as new questions.
