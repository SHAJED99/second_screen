# native/

Platform code that cannot live in Dart, per **ADR D-08**:

> Binding: no platform-driver logic in Dart. The Flutter layer consumes a
> capability/state contract and issues intents; it never speaks to a driver.

```
native/
└── windows/          C ABI surface for the Windows controller
    ├── include/tabbridge/tabbridge_native.h
    ├── src/tabbridge_native.cpp
    └── CMakeLists.txt
```

## What is here today

**Only a no-op symbol.** OPS-03's contract is to prove the *socket*, not the
protocol: one call must cross Dart → native → Dart and return. Nothing else
belongs here yet.

Explicitly absent, and not to be added without the gating decision:

| absent | gated by |
|---|---|
| IddCx virtual display driver, frame path | **D-09** |
| Desktop Duplication, encode pipeline | **D-09**, Q-05 |
| Low-level mouse/keyboard capture, edge FSM | **D-10** |
| UHID / AOA HID injection | R-10…R-13 |
| WinUSB / libusb integration | ADR C1, VP-001 V2b |
| Transport selection | **Q-03** |
| The platform method/event schema | **SH-04** — OPS-03 must not define it |

## Why this is a shared library (DLL), not a static library

OPS-03 was planned as a static library linked into `tabbridge.exe`. It is
built as a **shared library** instead, and the reason is the done-when:

> a no-op native call must cross Dart → native → Dart and return

`fvm flutter test` runs on the **Dart VM host**, not on `tabbridge.exe`. A
symbol linked statically into our executable is therefore unreachable from a
unit test — `DynamicLibrary.executable()` would resolve against the test
runner's binary. Proving the crossing with a static library would require an
`integration_test` dependency and a running app: heavier, and one more package
for a no-op probe.

A DLL keeps the proof to one plain unit test. It is still wired into the
Windows runner through CMake (`target_link_libraries`), and
`RUNTIME_OUTPUT_DIRECTORY` places it beside `tabbridge.exe` so the shipped app
resolves it normally. `native_bridge_test.dart` asserts that placement, so the
copy step cannot silently regress.

`package:ffi` is deliberately **not** a dependency: `dart:ffi` from the SDK
covers `DynamicLibrary`, `Int32` and `lookupFunction`. The package only adds
allocation and string helpers, which a no-op symbol does not need.

## Why there is no `native/android/`

Deliberate, not an oversight. The only native work the Android client needs is
**decode and fullscreen present** for Mode 1 — and that is gated by **D-09**
(frame path: VDD + Desktop Duplication vs own IddCx driver + swapchain).

Building a JNI skeleton now would mean inventing a boundary for work whose
shape is undecided, and ADR D-06 already settled that the renderer ships as an
APK installed over ADB rather than as a headless pushed process. When D-09 is
decided, `native/android/` gets created by that task, with a boundary that fits
the chosen frame path.

Until then the Android target is pure Dart and is built only as a regression
check.

## Rule

Anything added here must trace to a requirement in `project/docs/SRS.md` and
must not be gated by an open decision in `project/docs/ADR.md` §2.
