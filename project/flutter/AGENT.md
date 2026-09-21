# Flutter — agent rules

Copied here by `/init`. Edit freely; this copy is project-local.

Architecture: **GetX MVC template** (SHAJED99/getx_mvc).
Full how-to: `harness/stacks/flutter/SKILL.md` — read it before writing code.
Subsystem reference: `harness/stacks/flutter/deep-dive.md` — read on demand.

## Non-negotiables

| rule | |
|---|---|
| SDK | **`fvm flutter …` always**. A bare `flutter` rewrites `pubspec.lock` and breaks `pub get` for everyone |
| feature | one Dart library: screen + controller + use_case + repository via `part` |
| imports | the screen file owns **all** imports; `part` files declare none |
| privacy | feature classes are `_`-private; only the screen widget is public |
| flow | View → Controller → UseCase → Repository → Model |
| navigation | `Get.to(() => const Screen())` — **no named routes, no route table** |
| HTTP | extend `HttpRepository`, wrap in `errorHandler`, return `null` on failure |
| Dio | never construct one — `httpClient` already has base URL, token, timeout, logging |
| strings | `TextEnum.x.tr` — never a hardcoded display string |
| colors | `Theme.of(context)` only — never `Color(0xff…)` in a widget |
| text | `CustomText*` widgets — never a raw `TextStyle` |
| buttons | `OnProcessButtonWidget`, async `onTap` returning `bool?` |
| inputs | `OnTextInputWidgetUserField` |
| dialogs | `OnPopupWindowWidget` |
| spacing | constants from `lib/components.dart`, sizes via `.sp` (360×690) |
| logging | `devPrint` — never `print` |

Banned: `ElevatedButton`, `TextFormField`, `AlertDialog`, `Get.toNamed`,
`GetPage` route tables, `Bindings` classes, riverpod, go_router, bare
`flutter` commands, `GetStorage().erase()`.

## Commands

| job | command |
|---|---|
| install | `fvm install` then `fvm flutter pub get` |
| run | `fvm flutter run` |
| analyze | `fvm flutter analyze` |
| test | `fvm flutter test` |
| format | `dart format lib test` |

## Definition of done, Flutter

- [ ] `fvm flutter analyze` clean
- [ ] `fvm flutter test` passes
- [ ] no `pubspec.lock` or `generated_plugin_registrant.*` in `git status`
- [ ] new strings in `TextEnum`, new colors in the `ColorScheme`

## Atomic unit

A **feature library** is the atomic unit here — its four files compile
together, so sub-tasks inside one feature run **serially**. Parallelism
happens across features and across stacks. See `harness/decompose.md`.

## Layout

```
lib/
├── components.dart                 spacing, durations, app name
├── main.dart                       GetMaterialApp, _InitializedBinding
└── src/
    ├── controllers/
    │   ├── data_controllers/       global singletons (AuthController)
    │   └── screen_controllers/     per-feature private part files
    ├── core/
    │   ├── environment/  http/  localization/  theme/  use_case/
    ├── models/data/app_models/
    ├── utils/
    │   ├── dev_functions/  functions/  user_message/
    └── views/
        ├── screens/<feature>/      library head, owns imports
        └── widgets/                Custom* kit
```
