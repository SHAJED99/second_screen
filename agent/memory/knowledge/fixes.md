---
updated: 2026-12-13
tags: [fix]
---

# Fixes

Solved problems with their root cause. The highest-reuse file here — it
survives `/migrate` into future projects.

| symptom | root cause | fix | file |
|---|---|---|---|
| Tests could remove an existing app | Uninstall targeted the first device | Use simulated ADB by default. Require a serial, separate package and verified installation for hardware cleanup. | `hardware_test/apk_fixture.dart` |
| USB stayed connected while offline | Cable presence hid session loss | Settle each session from the same device listing and retry after recovery. | `tabbridge_connection_manager.cpp` |
| Android called Windows plugins | Startup always initialised the desktop | Select the Android client first. | `lib/main.dart` |
| Device lookup stopped polling | Timer depended on a successful load | Retain the snapshot and retry after errors. | `device_dashboard.dart` |
| Tray stayed empty | Missing icon and live counts | Bundle the icon and share dashboard snapshots across tabs. | `tray_controller.dart`, `app_shell.dart`, `pubspec.yaml` |
| Input Only reconnected every few seconds and blamed the phone | adb.exe reads stdin as Windows text: byte 26 (W, or a 26-count move) ends the stream | Talk to the adb server socket with `exec:`, which keeps every byte. | `h264.py` `phone_stream` |
| Update check blamed the internet | GitHub's API allows 60 anonymous requests an hour per address | Follow the `/releases/latest` redirect and read `SHA256SUMS.txt`. | `updates.dart` |
