---
updated: 2026-09-21
status: blocked-on-product-scope
question: Q-08
---

# Q-08 — input needed from the product owner

**Q-08 is blocked on product scope, not on research.**

No compatibility matrix is offered here. `q08-uhid-compatibility.md` establishes
that UHID availability is decided by **OEM SELinux policy, not Android
version**, so a support claim can only be made about devices that have been
tested — and the test set cannot be chosen until scope is stated.

Manufacturing a floor now would be a guarantee we cannot honour.

## Checklist — answers required

| # | question | why it changes the matrix |
|---|---|---|
| 1 | Minimum Android version, if any? | sets the low-end probe device; also decides whether cable-free pairing (11+) can be assumed |
| 2 | Which OEMs are supported? | each OEM is a separate policy risk; this is the main driver of matrix size |
| 3 | Which **tablet** models specifically? | the primary form factor per BRD §3 |
| 4 | Which **phone** models specifically? | BRD says phone *or* tablet; phones may be lower priority |
| 5 | **Samsung** — required? | dominant Android tablet vendor; Knox is the largest untested risk |
| 6 | **Xiaomi / Redmi** — required? | known to need the separate "USB debugging (Security Settings)" toggle |
| 7 | **Huawei** — required? | UHID open denied on at least one build; also non-GMS |
| 8 | **Pixel / AOSP** — required? | needed as a *baseline* even if not a target, to prove our code vs the device |
| 9 | Is USB-only acceptable for any device class? | if yes, AOA covers devices where UHID fails |
| 10 | Is "works on some devices, degrades on others" acceptable? | decides whether we need a runtime capability probe instead of a support list |

## Two questions the BRD never asked

**Q10 above is the important one.** There are two different products here:

| posture | consequence |
|---|---|
| **Support list** — we name devices that work | requires testing every named device; slow, honest, limited |
| **Capability probe** — we detect UHID at runtime and fall back to AOA | no support list; the product adapts per device; needs both paths built (O3) |

The probe posture makes the OEM-policy problem largely disappear, at the cost
of always shipping the AOA path. Given `q11-reboot-reconnect.md` shows AOA is
also the only transport with no reboot penalty, the case for building both is
now threefold: compatibility, reboot behaviour, zero-setup onboarding.

**Question 11 to add, then:** is the product allowed to say "this device
supports wireless control, that one needs a cable"?

## What happens once answered

| answer given | next step |
|---|---|
| a concrete device list | size the matrix from `q08-uhid-compatibility.md` §5 and run it |
| "probe at runtime, no list" | Q-08 stops blocking; O3 becomes the decision, and testing shifts to the fallback logic |
| no answer yet | Q-08 stays blocked; **Q-07 cannot be decided**, and neither can the Mode 2 architecture |

## Hardware availability

Also unknown and needed: **which of these devices are physically available to
this project?** The matrix in `q08-uhid-compatibility.md` assumes four devices
can be borrowed or bought. If only one device exists, that is not a smaller
matrix — it is a different plan, and the honest output becomes "verified on one
device" rather than a support claim.
