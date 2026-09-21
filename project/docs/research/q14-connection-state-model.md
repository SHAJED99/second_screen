---
updated: 2026-09-21
status: analysis
question: Q-14
---

# Q-14 — connection state model

Model only. Not implemented.

BRD §16 proposes one flat chain: Disconnected → Connecting → Connected →
Active → Reconnecting. Q-11 showed it cannot express *authorised but
unreachable*. The deeper problem is that a single chain conflates facts that
change independently.

**This model is factored: five independent axes, plus derived availability.**

## The axes

### A — Authorisation (durable; survives reboots)

| value | meaning |
|---|---|
| `UNKNOWN` | never seen |
| `UNAUTHORISED` | seen; RSA key not accepted |
| `AUTH_USB` | RSA host key accepted |
| `AUTH_WIFI` | wireless-debugging pairing record exists |
| `AUTH_BOTH` | both |
| `REVOKED` | user revoked authorisations |

### B — Reachability (volatile)

| value | meaning |
|---|---|
| `UNREACHABLE` | not on any transport |
| `USB_PRESENT` | enumerated on USB |
| `DISCOVERABLE` | answering mDNS, not yet connected |
| `REACHABLE` | address known and responding |

### C — Transport session

| value | meaning |
|---|---|
| `NONE` · `CONNECTING` · `USB` · `WIFI` · `BOTH` · `FAILED` | the live channel(s) |

### D — Device capabilities (probed, cached per device)

| capability | values |
|---|---|
| `uhid` | `UNKNOWN` · `AVAILABLE` · `DENIED_POLICY` (Q-08) |
| `aoa` | `UNKNOWN` · `AVAILABLE` · `NO_HOST_DRIVER` (Q-13) · `UNSUPPORTED` |
| `renderer` | `NONE` · `PUSHED_PROCESS` (Q-12 R3) · `APK` |

### E — Host capabilities (Windows side)

| capability | values |
|---|---|
| `display_driver` | `ABSENT` · `INSTALLED` |
| `input_capture` | `USER` · `SERVICE` (elevated-window coverage) |

## Derived — never stored

```
mode2_available = (uhid == AVAILABLE and transport in {USB, WIFI, BOTH})
               or (aoa  == AVAILABLE and transport == USB)

mode1_available = display_driver == INSTALLED
               and renderer != NONE
               and transport in {USB, WIFI, BOTH}
```

Deriving these is the point of the whole model: *why* a mode is unavailable
becomes answerable, instead of a single opaque "Disconnected".

## The state BRD §16 was missing

`A ∈ {AUTH_*} ∧ B = UNREACHABLE` — **authorised but unreachable**. Trust is
intact; the device is simply not listening. It is the normal state after an
Android reboot on Wi-Fi (Q-11 L9) and it is the only one requiring user action,
so it must be distinguishable from a transient drop.

## Event table

| event | effect |
|---|---|
| `usb_attached` | B → `USB_PRESENT`; attempt C |
| `usb_detached` | C drops USB; if no Wi-Fi, B → `UNREACHABLE`; `aoa` session lost |
| `wifi_lost` | C drops Wi-Fi; B → `UNREACHABLE` |
| `ip_changed` | B → `DISCOVERABLE`; re-resolve, reconnect |
| `mdns_seen` | B → `DISCOVERABLE` |
| `android_rebooted` (USB) | D.renderer → `NONE`; auto-recover; A unchanged |
| `android_rebooted` (Wi-Fi) | B → `UNREACHABLE`, **A unchanged** → the missing state; needs user |
| `wireless_debugging_disabled` | same as above; A unchanged |
| `windows_rebooted` | C → `NONE`, D.renderer → `NONE`; A, and A's keys, unchanged |
| `auth_revoked` | A → `REVOKED`; full re-pair required |
| `probe_uhid_failed` | `uhid` → `DENIED_POLICY` — **cache it**; do not retry per connect |
| `probe_aoa_no_driver` | `aoa` → `NO_HOST_DRIVER`; host-side remedy, not device-side |
| `mode_start` / `mode_stop` | session only; no axis changes |

## Shape

```mermaid
stateDiagram-v2
    [*] --> Unknown
    Unknown --> Unauthorised: discovered
    Unauthorised --> Authorised: RSA accepted / paired
    Authorised --> Unreachable: no transport
    Unreachable --> Authorised: usb_attached / mdns_seen
    Authorised --> Connecting: transport attempt
    Connecting --> Connected: channel up
    Connecting --> Failed: timeout
    Failed --> Unreachable: give up
    Connected --> Probing: capabilities unknown
    Probing --> Ready: probe complete
    Ready --> Active: a mode starts
    Active --> Ready: mode stops
    Connected --> Unreachable: transport lost
    Active --> Unreachable: transport lost
    Authorised --> Unknown: auth_revoked
```

`Unreachable` here always implies authorisation retained — that is the state
BRD §16 lacked. `Probing` is separate from `Connected` because capability
discovery (D) is what makes the derived rules meaningful.

## Design rules this model implies

| # | rule |
|---|---|
| N1 | authorisation and reachability are **never** collapsed into one value |
| N2 | capability results are cached per device; `DENIED_POLICY` is sticky until the OS build changes |
| N3 | mode availability is **derived**, never stored — so the UI can always state the reason |
| N4 | USB and Wi-Fi are modelled as distinct transports with distinct lifecycles, not one link |
| N5 | every transition is either auto-recoverable or needs-user; the model marks which, and only one is the latter |

Ready to become the connection manager's contract when implementation starts.
