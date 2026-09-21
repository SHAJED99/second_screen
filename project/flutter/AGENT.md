# Flutter — agent rules

TabBridge's Flutter workspace: the Windows controller UI and the Android
renderer APK's UI.

**Corrected 2026-09-22.** `/init` copied a generic getx_mvc template here that
never matched this project: it assumed an HTTP/API app and contradicted the
accepted architecture and the task contracts. TabBridge follows the project
documents — `project/docs/ADR.md`, `architecture.md`, `SRS.md` — and
`agent/memory/state/tasks.md`. Where any stack guidance disagrees with those,
they win.

## The binding rule — ADR D-08 / R-17

> No platform-driver logic in Dart. The Flutter layer consumes a
> capability/state contract and issues intents; it never speaks to a driver.

| Flutter owns | Native owns |
|---|---|
| dashboard, tray, settings, device management UI | display driver, frame path, encode |
| mode controls, resolution *selection* | input capture, edge FSM, UHID/AOA injection |
| connection status and the reason a mode is unavailable | adb, libusb, WinUSB, capability probing |

`test/integration/no_platform_logic_in_dart_test.dart` (INT-02) enforces this:
FFI, `DynamicLibrary`, `Process` and `MethodChannel` may appear only under
`lib/platform/`, and `lib/domain/` may not reach into `lib/platform/`.

## Non-negotiables

| rule | |
|---|---|
| SDK | **`fvm flutter …` always**. A bare `flutter` rewrites `pubspec.lock` and breaks `pub get` for everyone |
| dependencies | add one only when a task needs it. `dart:ffi` from the SDK covers the native boundary; `package:ffi` is deliberately absent |
| platform access | only through `lib/platform/` |
| domain purity | `lib/domain/` is plain Dart — no FFI, no I/O, testable without a build |
| colors | `Theme.of(context)` only — never `Color(0xff…)` in a widget |
| text | theme text styles — never a raw `TextStyle` in a widget |
| logging | no bare `print` |

## Layout

```
lib/
├── app/                    app shell, theme, navigation          FE-01
├── domain/
│   ├── connection/         the five ADR §5 axes + reasons        SH-01, SH-02
│   └── device/             identity, metrics, resolution         SH-03, BE-12
├── features/<feature>/     one folder per UI feature             FE-02…FE-07
└── platform/               the native boundary — FFI lives here
    ├── contract.dart       the channel schema                    SH-04
    ├── native_library.dart DLL discovery and loading
    ├── native_bridge.dart  the OPS-03 probe
    └── display_bridge.dart resolution options                    BE-12
```

`project/native/windows/` holds the C++ side; see `project/native/README.md`.

## Commands

| job | command |
|---|---|
| install | `fvm install` then `fvm flutter pub get` |
| analyze | `fvm flutter analyze` |
| test | `fvm flutter test` |
| format | `dart format lib test` |
| everything | `.\verify.ps1` / `.\verify-full.ps1` from the repo root |

`verify-full.ps1` is required on a clean checkout: the native tests load
`tabbridge_native.dll` from the Windows build output.

## Definition of done, Flutter

- [ ] `fvm flutter analyze` clean
- [ ] `fvm flutter test` passes
- [ ] no `pubspec.lock` or `generated_plugin_registrant.*` in `git status`
- [ ] no new dependency the task did not require
