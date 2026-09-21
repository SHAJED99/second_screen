---
updated: 2026-09-21
status: analysis
question: Q-11
---

# Q-11 — reboot and reconnect: the technical state machine

State only. No UX designed here.

## The state that exists

| # | state | lives where | survives device reboot | survives PC reboot |
|---|---|---|---|---|
| S1 | Developer Options enabled | device settings | ✅ | n/a |
| S2 | USB debugging toggle | device settings | ✅ | n/a |
| S3 | Wireless debugging toggle | device settings | ❌ **off on reboot** | n/a |
| S4 | RSA host-key authorisation ("always allow") | device, per host key | ✅ | ✅ (key is on the PC) |
| S5 | Wireless-debugging pairing record | device, per host | ✅ | ✅ |
| S6 | Wireless debugging **port** | runtime | ❌ **changes** | n/a |
| S7 | Device IP address | DHCP | ⚠️ may change | n/a |
| S8 | `adb tcpip` mode (legacy path) | runtime | ❌ reverts to USB | n/a |
| S9 | adb server process | PC | n/a | ❌ restarts |
| S10 | pushed shell process / UHID device | device RAM | ❌ | ❌ (killed with the link) |
| S11 | our own pairing/config record | PC disk | n/a | ✅ if persisted |

**The asymmetry that matters:** authorisation (S4, S5) is durable, but
*reachability* (S3, S6, S7) is not. The trust survives the reboot; the address
does not.

## Lifecycle walk

| # | transition | what is lost | automatable | needs the user |
|---|---|---|---|---|
| L1 | initial pairing, USB | — | connect on plug-in | approve the RSA prompt once |
| L2 | initial pairing, Wi-Fi | — | `adb pair` + connect | enable Wireless debugging; enter the pairing code |
| L3 | connected → active | — | ✅ | — |
| L4 | **Wi-Fi drop / IP change** | S7, S10 | ✅ re-resolve via mDNS, reconnect, re-push | no |
| L5 | **USB unplug / replug** | S10 | ✅ fully | no |
| L6 | **screen lock** | nothing | ✅ | no — HID persists; verify (Q-10 S2) |
| L7 | **unlock** | nothing | ✅ | no |
| L8 | **Android reboot — USB** | S8, S10 | ✅ fully, on replug; S4 still valid | **no** |
| L9 | **Android reboot — Wi-Fi** | S3, S6, S7, S10 | ❌ | **yes — re-enable Wireless debugging** |
| L10 | **Windows reboot** | S9, S10 | ✅ fully; S4/S5 keyed to the PC | no |
| L11 | **both rebooted, USB** | as L8 | ✅ | no |
| L12 | **both rebooted, Wi-Fi** | as L9 | ❌ | yes, as L9 |

## The single hard finding

**L9 is the only genuinely broken transition, and only on Wi-Fi.**

Wireless debugging is a per-boot toggle. After an Android reboot it is off, so
there is nothing on the network to discover — no host-side automation can
reach a device that is not listening. The pairing record (S5) survives, so the
user does **not** re-pair; they only re-enable the toggle. That is one Settings
visit, not a re-onboarding.

Over USB the equivalent transition (L8) is **fully automatic**: the RSA
authorisation persists, so replugging is sufficient.

### Known partial mitigations

| mitigation | availability |
|---|---|
| Android 13+ "trusted Wi-Fi network" keeps wireless debugging on | device- and version-dependent; unverified per OEM |
| a one-time USB connection after reboot re-arms the Wi-Fi path | requires the cable we were trying to avoid |
| AOA / OTG entirely | no debugging state at all — nothing to lose on reboot, but USB-only |

**AOA is immune to this whole section.** It holds no device-side state: no
debugging toggle, no pairing, no port. That is a second structural argument for
keeping AOA in the design, independent of the Q-08 compatibility argument.

## Does an installed APK change anything?

| capability | APK helps | why |
|---|---|---|
| re-enable Wireless debugging after reboot | **no** | a normal app cannot toggle a Developer Option |
| restore its own shell/ADB privilege | **no** | privilege comes from adb, not from being installed |
| be reachable after reboot | **yes** | an autostarted foreground service can hold a socket and announce itself |
| device-initiated reconnect | **yes** | the only way the *tablet* can call the PC |
| guide the user through L9 | **yes** | deep-link to Developer Options, explain the step |

So an APK **cannot fix L9's cause**, but it can *detect* it, *explain* it, and
provide a non-ADB channel for everything that is not input injection.

That distinction is the real content of the A/B/C choice in Q-09: an app buys
reachability and guidance, never privilege.

## Implications carried forward

| # | implication |
|---|---|
| I1 | USB and Wi-Fi are not interchangeable transports; they have **different lifecycles**, not just different bandwidth |
| I2 | Wi-Fi + Android reboot always costs one user action, in every design examined |
| I3 | AOA is the only path with no reboot penalty |
| I4 | the connection-state machine in BRD §16 is missing a state: *authorised but unreachable* |
| I5 | Q-03's transport choice now has a lifecycle dimension, not only a performance one |

I4 is worth acting on: "Disconnected → Connecting → Connected → Active →
Reconnecting" cannot express "we are paired and trusted, but the device is not
listening and only you can fix that."
