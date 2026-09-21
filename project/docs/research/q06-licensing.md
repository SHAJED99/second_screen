---
updated: 2026-09-21
status: analysis
question: Q-06
---

# Q-06 — licensing, reuse and distribution

Analysis only. Not legal advice — before shipping commercially, a lawyer
reviews the final component list.

## The components in play

| component | licence | role | reuse risk |
|---|---|---|---|
| MS `Windows-driver-samples` IndirectDisplay | MIT | IddCx starting point | none |
| **VDD** (VirtualDrivers/Virtual-Display-Driver) | **MIT** | ready IddCx 1.10 driver | none — MIT is safe in any model |
| **scrcpy** (+ its device server) | **Apache-2.0** | Android control, UHID/AOA injection | none — patent grant included |
| **adb** / AOSP platform-tools | Apache-2.0 | discovery, auth, transport | none |
| **Shizuku / Shizuku-API** | Apache-2.0 | shell-UID bridge on device | none |
| **Sunshine** | GPL-3.0 | encode + stream host | **viral** |
| **Moonlight** | GPL-3.0 | Android stream client | **viral** |
| **Deskflow** (and dead forks Input Leap, Barrier) | **GPL-2.0** + OpenSSL exception | edge-crossing KVM server | **viral** |
| Input Leaf (Android client) | verify before use | Deskflow client for Android | unknown |
| Amyuni `usbmmidd` | proprietary, redistributable | alternative virtual display | terms review |

**The good news is larger than the Q-01 note implied.** Every component we
actually *need* — VDD, scrcpy, adb, Shizuku, the MS sample — is MIT or
Apache-2.0. The GPL components are the ones we would fork to save time, not
the ones we depend on.

## Decision matrix

| | Closed-source | Open-source (GPL-3) | Open-source (MIT/Apache) |
|---|---|---|---|
| VDD (MIT) | ✅ reuse freely | ✅ | ✅ |
| scrcpy / adb / Shizuku (Apache-2.0) | ✅ reuse freely | ✅ | ✅ (Apache→MIT project: keep NOTICE) |
| MS IddCx sample (MIT) | ✅ | ✅ | ✅ |
| Sunshine / Moonlight (GPL-3) | ❌ reference only | ✅ fork | ❌ |
| Deskflow (GPL-2) | ❌ reference only | ⚠️ GPL-2-only is **incompatible** with GPL-3 | ❌ |
| Driver signing | EV cert, ~$200–500/yr + vetting | SignPath Foundation, free | SignPath, free |
| Sell licences / subscriptions | ✅ straightforward | ⚠️ possible but source must ship | ✅ |
| Keep the display pipeline proprietary | ✅ | ❌ | ✅ |

⚠️ **A trap worth naming:** GPL-2.0-*only* and GPL-3.0 are mutually
incompatible. Forking Deskflow (GPL-2) *and* Sunshine (GPL-3) into one binary
is not permitted regardless of how open TabBridge is. Going open-source does
not hand you both.

## Can process boundaries isolate the GPL?

This is the question that decides whether "closed-source but fork Sunshine"
exists as an option. Per the [FSF's own FAQ](http://www.gnu.org/licenses/gpl-faq.html):

| arrangement | FSF position |
|---|---|
| shipping separate programs together | mere aggregation — permitted |
| pipes, sockets, CLI args between programs | "normally separate programs" |
| but: exchanging complex internal data structures | may become one combined work |
| linking a library into our process | combined work — copyleft applies |

So a proprietary TabBridge **shelling out to `adb.exe`** is uncontroversial —
and moot, since adb is Apache anyway. A proprietary TabBridge **driving a
forked Sunshine over a socket** is the grey zone: the communication would be
intimate (frame negotiation, codec state, input channel), which is precisely
the case the FSF says may combine the works. And it is ultimately for courts,
not the FAQ, to settle.

**Recommendation on this specific point: do not build the business on that
grey zone.** If TabBridge is closed, treat GPL code as read-only reference.
The permissive components already cover the real dependencies.

## Driver signing, by model

| model | path | cost | note |
|---|---|---|---|
| closed-source | EV cert → attestation signing | ~$200–500/yr + token + vetting | no Windows Update retail publication; ship in own installer |
| open-source | SignPath Foundation (OSS programme) | free | subject to their eligibility and review |
| either | ship **VDD's already-signed** driver as a prerequisite | none | user installs a third-party driver; weaker UX and trust story |

The third row is underrated: it removes driver signing from the critical path
entirely, at the cost of the install flow saying someone else's name.

## Commercial distribution

| factor | closed | open |
|---|---|---|
| revenue | licence, subscription, pro tier | support, hosting, dual-licence, donations |
| Play Store (Android client) | fine | fine — GPL is generally OK on Play, unlike Apple's store |
| Microsoft Store (Windows app) | fine | fine; driver install may need sideloading regardless |
| bundling adb/scrcpy binaries | fine — Apache-2.0, keep LICENSE + NOTICE | fine |
| competitive moat | the driver + pipeline stay private | none; but community contribution and trust rise |

**Precedent worth noting:** Synergy is a commercial product built on the
GPL-2 Deskflow codebase, which works because they hold the copyright. That
suggests a fourth path — *negotiate a commercial licence* with a copyright
holder — though it only applies where one entity owns the code.

## What is safe to reuse, under any model

```
VDD (MIT) ....................... virtual display driver
MS IddCx sample (MIT) ........... if we build our own driver
scrcpy + server (Apache-2.0) .... UHID / AOA / SDK injection, device control
adb (Apache-2.0) ................ discovery, pairing, transport tunnel
Shizuku-API (Apache-2.0) ........ shell-UID bridge, if we go that route
```

That list alone is enough to build both modes. Nothing GPL is required.

## Open point for the human

The trade-off is genuinely unresolved and is a **business** call, not a
technical one:

- **Closed** buys a moat and a clean revenue model; costs an EV certificate,
  all the driver maintenance, and forfeits the fastest route to a working
  Mode 1 (forking Sunshine).
- **Open** buys free signing, legal simplicity, and forkable prior art for
  both modes; costs the moat, and GPL-2 vs GPL-3 still forces a choice
  between the Deskflow lineage and the Sunshine lineage.
