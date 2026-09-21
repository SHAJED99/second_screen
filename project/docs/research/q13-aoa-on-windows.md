---
updated: 2026-09-21
status: analysis
question: Q-13
---

# Q-13 — AOA on Windows

AOA became load-bearing across two earlier findings (Q-08 compatibility floor,
Q-11 reboot immunity). This asks whether Windows can actually carry it.

**Do not read scrcpy's OTG feature as proof TabBridge can ship the same
experience.** scrcpy is a developer tool whose users are told to run Zadig when
it fails. A consumer installer cannot say that.

## How AOA works, and where Windows intrudes

| step | what happens |
|---|---|
| 1 | host sends a vendor command on EP0 asking the device to enter accessory mode |
| 2 | device **drops off the bus and re-enumerates** with Google's VID `0x18D1` and an accessory PID |
| 3 | host registers HID descriptors over AOAv2 and sends HID reports |
| 4 | Android treats the result as a **physical** keyboard/mouse |

AOAv1 exists since API 12; **AOAv2 — the HID part we need — since API 16**
(Android 4.1). Device-side version support is therefore a non-issue.

Step 2 is where Windows intrudes: the re-enumerated device is a *new* USB
device needing a *new* driver binding, and libusb on Windows can only talk to
a device bound to **WinUSB** (or libusbK/libusb0).

## The driver problem, stated precisely

| requirement | detail |
|---|---|
| host library | libusb-1.0 (or equivalent) |
| Windows backend | needs WinUSB bound to the accessory-mode interface |
| normal state | in accessory mode the device is unbound / has no matching driver |
| Zadig | the manual fix; based on **libwdi**, which is **LGPL-3** |
| programmatic fix | ship a signed WinUSB INF for the accessory VID/PID and install it |

**The installer question is answerable: yes, in principle.** Shipping a WinUSB
INF for `0x18D1` + accessory PIDs and installing it silently is standard
practice. But it costs:

- a **second signing burden** — the INF/catalogue needs signing too (Q-06's EV
  certificate covers this; an open-source project's SignPath route may not)
- a driver installation step in our installer, i.e. an elevation prompt
- if instead we embed libwdi, an **LGPL-3 obligation** (dynamic linking plus
  relink rights) — manageable, but it must be deliberate

## Known Windows-specific failure cases

| # | failure | source |
|---|---|---|
| W1 | `ERROR: Could not find any USB device` on `--otg` | scrcpy FAQ, referred to issue #3654 as "might be drivers issues" |
| W2 | ADB's own driver claims the device interface, blocking libusb | inherent to the two-driver situation |
| W3 | driver binding lost across the accessory-mode re-enumeration | inherent to step 2 |
| W4 | per-OEM USB driver packages overriding the binding | inferred, common on Windows |

W1 is the one that matters: scrcpy's maintainers do not treat it as solved, and
they point users at a comment thread rather than a fix.

## Behaviour across the lifecycle

| event | AOA behaviour | vs UHID/ADB |
|---|---|---|
| initial setup | no device-side setup at all — no Developer Options, no pairing | UHID needs Developer Options |
| reconnect after unplug | host re-triggers accessory mode automatically | ADB reconnects automatically too |
| **Android reboot** | **nothing to restore** — no device-side state exists | Wi-Fi path needs the toggle re-enabled (Q-11 L9) |
| Windows reboot | re-trigger on next enumeration | adb server restarts, reconnects |
| Wi-Fi | **impossible** — USB only | UHID works over Wi-Fi |
| multiple devices | all accessory-mode devices share VID/PID; **must disambiguate by serial** | adb has real serials natively |

## AOA vs UHID — honest comparison

| | AOA | UHID |
|---|---|---|
| device-side setup | **none** | Developer Options + authorise |
| device-side state to lose | **none** | debugging toggle, port, pairing |
| wireless | ❌ | ✅ |
| OEM policy risk (Android side) | **low** — protocol-level | **high** — SELinux policy, Q-08 |
| host driver risk (Windows side) | **high** — W1–W4 | **low** — standard adb |
| multi-device identity | weak, by serial | strong |
| carries the Mode 2 HID path | yes, by design | yes |

**The risks are mirror images.** UHID's risk lives on the Android side and
varies by OEM; AOA's lives on the Windows side and is ours to fix with an
installer. A Windows-side risk we control is generally preferable to an
Android-side one we cannot — which strengthens O3, provided W1 is genuinely
solvable by a signed INF.

## What must be validated on hardware

| # | check | pass criterion |
|---|---|---|
| V1 | stock `scrcpy --otg` on a clean Windows 11 machine | works, or fails exactly as W1 |
| V2 | after installing a WinUSB binding for the accessory PID | reliably detected |
| V3 | does ADB and AOA coexist on one device | both usable, or documented conflict |
| V4 | unplug/replug ×10 | binding survives every time |
| V5 | after Android reboot | accessory mode re-triggers with no user action |
| V6 | two devices attached | disambiguated correctly |

V1 and V2 together answer "can an installer configure everything required" —
the question that decides whether AOA is a shippable fallback or a developer
trick.

## Conclusion

| claim | verdict |
|---|---|
| AOA can carry Mode 2's HID path | **yes** — AOAv2 HID, since API 16 |
| AOA is immune to reboot and needs no device setup | **yes** — its main strength |
| AOA works on Windows out of the box | **no** — W1 is documented and unresolved upstream |
| an installer can fix it | **probably** — signed WinUSB INF; V2 must confirm |
| AOA is a viable consumer fallback | **unproven** — hinges on V1/V2 |

No new question raised. V1–V6 join the single hardware sweep.
