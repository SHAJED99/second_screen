---
updated: 2026-09-21
status: procedure — NOT EXECUTED, awaiting a clean host and the EV certificate
covers: Q-13 V1, V2a, V2b
host class required: W-CLEAN
---

# VP-001 — clean Windows 11 procedure for V1 / V2a / V2b

Written to be executed later, by someone else if need be. Nothing here has
been run. The contaminated Windows 10 host must not be used for any of it.

## Shared prerequisites

| # | requirement | why |
|---|---|---|
| S1 | **Windows 11, freshly imaged**, never had Zadig, libwdi, spacedesk, scrcpy, adb, or any OEM Android/USB package | a host that has had any of these cannot tell us what a user's machine does |
| S2 | image captured/snapshotted **before** the first cable connection | every test must be repeatable from the same baseline; a VM snapshot or a disk image both work |
| S3 | the Android device's **AOA accessory session must be free** — no app on the device holding it | **added by CF-5.** VR-002 failed to observe a transition precisely because a competitor held the session |
| S4 | device inventory recorded: manufacturer, model, Android release, SDK, build id, ABI, serial | results are per-device; no general claim is made |
| S5 | `harness/phase0-snapshot.ps1` copied to the host | same evidence format as VR-001/VR-002, so records are comparable |
| S6 | no product code. Stock binaries and the throwaway harness only | ADR unaffected by validation convenience |

**Baseline capture before every test:** run the harness into
`evidence/<test>-pre/`, and again into `evidence/<test>-post/`. Diff the
`VID_18D1` nodes and bindings, as VR-002 did.

---

## V1 — stock `scrcpy --otg` on a clean host

### Prerequisites
S1–S6. Portable scrcpy, extracted not installed. Device connected by USB only.
USB debugging **off** — `--otg` is documented to need neither adb nor
debugging, and that claim is part of what V1 tests.

### Objective
Determine whether scrcpy's OTG path works on a clean Windows 11 machine with
no driver intervention, or reproduces the documented
`ERROR: Could not find any USB device`.

This measures **the platform**, not scrcpy. It establishes whether AOA is
reachable on Windows without a driver step at all.

### Expected result
Unknown, deliberately. scrcpy's FAQ records the failure as unresolved
upstream, so either outcome is informative.

### Evidence to capture
| # | item |
|---|---|
| E1 | pre/post harness captures |
| E2 | full scrcpy console output, verbatim, including the exact error string |
| E3 | Device Manager state of the device node: bound driver, service, INF, provider |
| E4 | `MI_00` / `MI_01` compatible IDs and hardware IDs |
| E5 | PID and `bcdDevice` in accessory mode |
| E6 | `usbflags` entry created for the accessory PID, if any |
| E7 | SetupAPI log section for the arrival |

### PASS / FAIL
| outcome | verdict |
|---|---|
| OTG works, device controllable, no driver step | **PASS** |
| `Could not find any USB device`, or no usable interface | **FAIL — W1 reproduced** |
| device never leaves normal mode | **BLOCKED** — check S3 first |

### Conclusion allowed
- **PASS** → AOA is reachable on a clean host without an INF. The signed INF
  may still be needed for devices that behave differently; V1 alone cannot
  generalise past this device.
- **FAIL** → confirms the INF is required, which is what CF-4 already implies.
  V1 then exists to document the out-of-box user experience, not to change the
  plan.

---

## V2a — accessory interface binding and open

### Prerequisites
S1–S6, plus V1 executed and recorded first (its outcome is V2a's baseline).
A WinUSB INF matching the accessory interface, **test-signed only**, with test
signing enabled on the host. Test signing is acceptable here and **must not**
be read as evidence for V2b.

The INF must cover the accessory PID matrix, not one PID:

| PID | meaning |
|---|---|
| `2D00` | accessory |
| `2D01` | accessory + ADB |
| `2D02` … `2D05` | accessory with audio and/or ADB variants |

and match on hardware ID `USB\VID_18D1&PID_2D0x&MI_yy`, because a hardware-ID
match outranks the `USB\MS_COMP_MTP` compatible-ID match seen in CF-3. The
interface index varies with whether ADB is present, so both must be covered.

### Objective
Determine whether, in accessory mode, a WinUSB INF binds to the **accessory**
interface and whether a host process can open it and complete AOA HID traffic.

### Expected result
Binding succeeds and the interface opens. CF-3 says WCID will not do this by
itself, so the INF is the mechanism under test.

### Evidence to capture
| # | item |
|---|---|
| E8 | which node the INF bound to, and which it did not |
| E9 | that the bind beat `MS_COMP_MTP` rather than losing to an MTP driver |
| E10 | `CreateFile` + `WinUsb_Initialize` result, or the exact win32 error |
| E11 | AOA HID register / report / unregister round trip |
| E12 | whether the ADB interface stayed bound to in-box WinUSB alongside |

### PASS / FAIL
| outcome | verdict |
|---|---|
| binds, opens, HID reports delivered and observed on the device | **PASS** |
| binds but will not open | **FAIL** — record win32 error and any exclusive holder |
| an MTP driver wins the match | **FAIL** — INF ranking problem, record both candidates |
| accessory mode never entered | **BLOCKED** — S3 |

### Conclusion allowed
- **PASS** → the *mechanism* works. It does **not** prove shippability;
  test signing is not a distribution path. V2b remains outstanding.
- **FAIL** → AOA cannot be made to work as a user-facing fallback by this
  route, which would put ADR **D-07**'s AOA half genuinely at risk and require
  a decision, not a workaround.

---

## V2b — production-style signed INF

### Prerequisites
S1–S6, V2a **PASS**, plus:

| # | requirement |
|---|---|
| S7 | the project's **EV code-signing certificate** on hardware token (ADR D-01, C1) |
| S8 | Microsoft Partner Center hardware account, attestation signing submission completed |
| S9 | **test signing OFF**, Secure Boot **ON**, a normal retail Windows 11 configuration |
| S10 | the same INF as V2a, now attestation-signed, packaged as the installer would ship it |

### Objective
Determine whether the signed INF installs and binds on an ordinary user
machine with no developer configuration — the question that separates a
shippable fallback from a developer trick.

### Expected result
Silent install, correct binding, no signature warning, no Secure Boot conflict.

### Evidence to capture
| # | item |
|---|---|
| E13 | `pnputil /add-driver /install` output and exit code |
| E14 | the installed OEM INF name and catalogue signature chain |
| E15 | any elevation prompt or warning dialog the user would see, verbatim |
| E16 | binding state after install, and after a reboot |
| E17 | full V2a functional round trip repeated under production signing |
| E18 | uninstall/rollback behaviour |

### PASS / FAIL
| outcome | verdict |
|---|---|
| installs and binds with no test signing, survives reboot, HID works | **PASS** |
| requires test signing, or any signature warning | **FAIL** |
| installs but loses the binding after reboot | **FAIL** |

### Conclusion allowed
- **PASS** → AOA is a shippable consumer fallback. ADR **D-07** is validated
  end to end and **D-04**'s "USB-only is acceptable" has something real to fall
  back to.
- **FAIL** → the AOA fallback is not shippable by this route. D-05's probe rule
  would have no second leg on devices where UHID is denied, and that is a
  decision for the product owner, not an engineering workaround.

---

## Execution order and stop rules

```
V1  ──► V2a ──► V2b
 │       │       │
 └ any FAIL: record, stop, report. Do not improvise a fix mid-sweep.
```

| rule | |
|---|---|
| R1 | never substitute a contaminated host for W-CLEAN |
| R2 | never install libwdi or Zadig, at any point |
| R3 | re-image between tests if any driver state was changed |
| R4 | one device's result is one device's result |
| R5 | V2a PASS under test signing is **not** evidence for V2b |
| R6 | no ADR amendment from this procedure without the product owner |

## Currently blocking

| blocker | needed from |
|---|---|
| clean Windows 11 host | product owner — spare machine, VM with USB passthrough, or a reimage |
| EV certificate + Partner Center account | product owner — ADR D-01 made this a project requirement |
| a device with a free AOA session | product owner — CF-5 |
