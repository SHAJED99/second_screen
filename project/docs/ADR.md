---
updated: 2026-09-22
status: accepted — seven decisions made; two remain
decided: 2026-09-21 by the product owner
evidence: project/docs/research/ (closed 2026-09-21)
---

# ADR — TabBridge architecture

Nothing is implemented. Six decisions are now made and binding; two remain
open, plus transport and codec which stay measurement-gated by design.

## 1. Decisions made

| id | decision | choice | binding consequences |
|---|---|---|---|
| **D-01** | Distribution | **Closed-source, proprietary** | no GPL-2/GPL-3 code enters TabBridge; MIT/Apache-2.0 reusable subject to notice; **EV certificate + signing infrastructure are project requirements**, covering both the display driver and the AOA WinUSB INF |
| **D-02** | OEM support list | **None defined** — superseded by D-05 | no universal-compatibility claim may be made |
| **D-03** | Minimum Android version | **None invented** | platform requirements are surfaced as *runtime capabilities*, not a version gate |
| **D-04** | USB-only fallback | **Acceptable** where UHID is unavailable | a device may legitimately be wireless-incapable for Mode 2 |
| **D-05** | Compatibility strategy | **Runtime capability probing** | no hardcoded device list as the primary mechanism; both input paths must exist |
| **D-06** | Mode 1 APK | **Yes — auto-installed over ADB** | the headless renderer (R3) is **not** the primary path; user never installs by hand |
| **D-07** | Mode 2 input paths | **Both UHID and AOA** | follows from D-05; both are first-class, neither is optional |
| **D-08** | Windows shell | **Flutter + native components** | Flutter owns UI only; all OS-level work sits behind clean native interfaces |
| **D-11** | Structured data across the native C ABI | **UTF-8 JSON strings** | scalars stay on the packed int ABI; structured payloads cross as heap JSON that Dart parses and then frees |
| **D-12** | How a transport attempt ends | **`usb_connected` + `transport_failed` events** | an authorised live adb USB link is the provisional `USB` session; **Q-03 stays open** |

### D-05 — the probe rule, normative

```
uhid == AVAILABLE                        → Mode 2 via UHID
uhid != AVAILABLE and aoa == AVAILABLE
                     and transport == USB → Mode 2 via AOA
otherwise                                 → Mode 2 unavailable, with a stated reason
```

"With a stated reason" is binding: the UI must distinguish *OEM policy denied
UHID* from *no USB driver* from *not connected*. This is why mode availability
is derived and never stored (§4, N3).

### D-11 — the JSON boundary, normative

Decided 2026-09-22, after BE-01 became the first task needing to carry
structured data across the boundary. BE-07, BE-08, BE-09 and BE-12 all fit in
a packed `int32`/`int64`; a `List<DeviceIdentity>` does not.

JSON is the **transport representation of the SH-04 schema**, not a new schema.
Field names are SH-04's; nothing is renamed on the wire.

| rule | |
|---|---|
| encoding | UTF-8, null-terminated. Never UTF-16, never a length prefix |
| ownership | native allocates, **Dart frees**. Every returning function has a matching free |
| lifetime | Dart copies the bytes into a Dart `String`, then frees immediately. The pointer is invalid afterwards |
| failure | `NULL` means the call failed. `NULL` is never a valid payload, so an empty result is `[]` or `{}`, never null |
| shape | objects for records, arrays for lists |
| scope | structured data only. Scalars stay on the packed int ABI — converting them would be slower and no clearer |

Binding: a returning function without a matching free is a leak by
construction, so the two are declared together in the same header.

### D-08 — the ownership line

| Flutter owns | Native owns |
|---|---|
| dashboard, settings, device management UI | IddCx virtual display driver integration |
| mode controls, resolution selection | display transport, Desktop Duplication where applicable |
| connection status | encode / decode pipeline |
| system tray UI where practical | low-level mouse/keyboard capture, edge FSM |
| | HID injection: UHID and AOA |
| | WinUSB / libusb integration |

Binding: **no platform-driver logic in Dart.** The Flutter layer consumes a
capability/state contract (§4) and issues intents; it never speaks to a driver.

## 2. Decisions remaining

| id | decision | why still open | gated by |
|---|---|---|---|
| **D-09** | Display driver: adopt **VDD** (MIT) or build our own **IddCx** driver | D-01 removed the licence angle — both are MIT, and closed-source means an EV certificate either way. The remaining trade is **frame path**: our own driver unlocks IddCx swapchain delivery (F1, no capture step); VDD largely commits us to Desktop Duplication (F2, one extra copy) | partly measurement (M8), partly appetite for driver maintenance |
| **D-10** | Input capture: user-process hooks, or a **SYSTEM service** | a normal-integrity process cannot swallow input bound for elevated windows; Mouse Without Borders ships this as an opt-in service for exactly this reason, with a documented security cost | deferrable to implementation; decide before Mode 2 is called complete |

Deliberately **not** frozen, as instructed:

| item | status |
|---|---|
| transport (Q-03) | measurement-gated — M1, M2, M3, M5, M9 |
| codec (Q-05) | measurement-gated — M6, M7, M8 |

## 3. Architecture candidates — post-decision

Struck candidates are recorded so the reasoning survives.

### Mode 1 — display

| candidate | status |
|---|---|
| **M1-A** VDD + Desktop Duplication | **live** — D-09 |
| **M1-B** own IddCx driver + swapchain | **live** — D-09 |
| Amyuni `usbmmidd` | **struck** — closed third-party, no source control over a core component |
| Miracast sink · DDA-only · WDDM miniport | **struck** — cannot create a display, or obsolete |

### Mode 1 — Android renderer

| candidate | status |
|---|---|
| **R2** APK, auto-installed over ADB | **selected — D-06** |
| R1 APK, hand-installed | struck — D-06 removes the friction |
| R3 pushed `app_process` + SurfaceControl | **struck as primary.** Inferred, never demonstrated; OEM compositor divergence (U5) would force the APK as fallback anyway |
| R4 Moonlight · R5 browser | struck — GPL-3 / not viable for a monitor |

### Mode 2 — input

| candidate | status |
|---|---|
| **M2-C** UHID + AOA, capability-based | **selected — D-05, D-07** |
| M2-A UHID only | struck — strands devices whose OEM denies `/dev/uhid` |
| M2-B AOA only | struck — no wireless Mode 2, contradicts BRD §15 |
| SDK injection · accessibility · root | struck — no real pointer, or unacceptable |

### What D-01 struck outright

Sunshine, Moonlight, Deskflow, Input Leap, Barrier — all GPL, all reference
material only. **Reusable under D-01:** VDD (MIT), Microsoft's IddCx sample
(MIT), scrcpy and its device server (Apache-2.0), adb (Apache-2.0).

⚠️ **libwdi is LGPL-3.** If AOA's WinUSB binding embeds it, that is an LGPL
obligation inside a proprietary product. Prefer shipping our **own signed
WinUSB INF** (already required by D-01's signing plan) over embedding libwdi.

## 4. Layered architecture

```
                         TABBRIDGE
                             │
        ┌────────────────────┼────────────────────┐
        ▼                    ▼                    ▼
   Device Layer        Display Layer         Input Layer
        │                    │                    │
   ADB / libusb        IddCx virtual        UHID + AOA
   discovery, auth       display            (D-07, both)
   capability probe    ⟨D-09⟩ frame path    capture + edge FSM
        │              APK renderer (D-06)        │
        └────────────────────┼────────────────────┘
                             │
                  Connection / Capability Layer
                      (5 axes — §5)
                             │
                      Transport Layer
                             │
                    USB · Wi-Fi · ADB
                             │
                      Android Device
```

| layer | owns | tech |
|---|---|---|
| **Device** | discovery, pairing, authorisation, device info, **capability probe** | native (adb, libusb) |
| **Display** | virtual monitor, frame acquisition, encode, aspect-locked resolutions | native |
| **Input** | Windows capture + swallow, edge FSM, UHID and AOA injection | native |
| **Transport** | USB and Wi-Fi as distinct lifecycles | native |
| **Connection/Capability** | the five axes; derives mode availability | native, exposed to Flutter |
| **Windows UI** | dashboard, tray, settings, resolution, status | **Flutter** |
| **Android UI/Renderer** | fullscreen present; status and disconnect | APK — Flutter UI, native render path |

Invariant: Windows Display Settings owns arrangement (BRD §13); TabBridge owns
resolution only; Mode 2 never carries video; capability results cached per
device.

## 5. Connection manager contract

Model: `research/q14-connection-state-model.md`.

| axis | values | volatility |
|---|---|---|
| **Authorisation** | `UNKNOWN` `UNAUTHORISED` `AUTH_USB` `AUTH_WIFI` `AUTH_BOTH` `REVOKED` | durable |
| **Reachability** | `UNREACHABLE` `USB_PRESENT` `DISCOVERABLE` `REACHABLE` | volatile |
| **Transport session** | `NONE` `CONNECTING` `USB` `WIFI` `BOTH` `FAILED` | volatile |
| **Device capabilities** | `uhid`: `UNKNOWN`/`AVAILABLE`/`DENIED_POLICY` · `aoa`: `UNKNOWN`/`AVAILABLE`/`NO_HOST_DRIVER`/`UNSUPPORTED` · `renderer`: `NONE`/`APK` | cached per device |
| **Host capabilities** | `display_driver`: `ABSENT`/`INSTALLED` · `input_capture`: `USER`/`SERVICE` (D-10) | per install |

```
mode2_available = (uhid == AVAILABLE and transport in {USB, WIFI, BOTH})
               or (aoa  == AVAILABLE and transport == USB)

mode1_available = display_driver == INSTALLED
               and renderer == APK
               and transport in {USB, WIFI, BOTH}
```

| # | binding rule |
|---|---|
| N1 | authorisation and reachability never collapsed |
| N2 | capability results cached; `DENIED_POLICY` sticky until the OS build changes |
| N3 | **mode availability derived, never stored** — the UI must always state the reason (D-05) |
| N4 | USB and Wi-Fi are distinct transports with distinct lifecycles |
| N5 | every transition marked auto-recoverable or needs-user |

`AUTH_* ∧ UNREACHABLE` — *authorised but unreachable* — is mandatory.

### D-12 — the transport attempt, normative

Decided 2026-09-22 (INT-TRANSPORT), when INT-01 found that q14's diagram
draws `Connecting → Connected: channel up` and `Connecting → Failed` but its
event table has neither, so `usb_attached` left a USB device in `CONNECTING`
for good. Two events are added to q14's table; every existing row keeps its
meaning and its index.

| event | effect | recovery |
|---|---|---|
| `usb_connected` | C: `CONNECTING` → `USB` (`WIFI` → `BOTH`); B follows C | auto |
| `transport_failed` | C: `CONNECTING` → `FAILED`; a live channel is untouched | needs-user |

**Provisional:** until Q-03 is measured, an **authorised, live adb connection
over USB** (`adb devices` = `device`) is what raises `usb_connected`; a USB
device adb lists in any other state raises `transport_failed`. This is not the
Mode 2 transport architecture — Q-03 may replace what counts as the channel
without changing these events.

## 6. Consequences accepted

| # | consequence |
|---|---|
| C1 | **EV certificate and signing infrastructure are project requirements** — display driver *and* WinUSB INF |
| C2 | Two input paths must be built, tested and maintained; neither is optional |
| C3 | No universal Android compatibility claim; support is capability-based and validated per device |
| C4 | An Android APK exists and must be built, signed, versioned and auto-installed over ADB |
| C5 | Auto-install over ADB is user-visible and revocable; onboarding must account for it |
| C6 | Mode 2 over Wi-Fi still costs one user action after an Android reboot (Q-11 L9); AOA/USB is the only reboot-immune path |
| C7 | Flutter cannot host driver logic; the native/Dart interface is a first-class contract, not glue |
| C8 | D-09 and D-10 remain; the architecture is stable either way, so implementation can begin on layers they do not touch |
