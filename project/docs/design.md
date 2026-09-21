---
updated: 2026-09-21
status: draft
---

# Design — TabBridge

## Screens

```
App
├── Splash
├── Auth
│   ├── Login
│   └── Register
└── Dashboard
    └── …
```

## Navigation

Direct routing only — `Get.to(() => const Screen(arg))`. No route table.
Arguments are typed constructor parameters, which makes each screen's inputs
a real contract.

| from | to | trigger |
|---|---|---|

## Tokens

Colors come from the `ColorScheme`, text from `CustomText*`, spacing from
`components.dart`. Never hardcode.

| token | light | dark | used for |
|---|---|---|---|

## States per screen

| screen | loading | empty | error | success |
|---|---|---|---|---|
