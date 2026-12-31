---
updated: 2026-12-31
---

# Progress

Newest first. Last 10 sessions kept in full; older rolled into the summary
at the bottom.

| date | task | status | note |
|---|---|---|---|
| 2026-12-31 | OPS docs | done | README rewritten for users; details moved to `user-guide.md` and `development.md`; old prototype and version notes removed. |
| 2026-12-31 | FE-10 v0.19.2 | tested | Phone app uses the TabBridge icon: adaptive on Android 8+, rounded on Android 7. Viewer 0.19. Seen on an Android 15 emulator launcher; not on a real phone. Also: Input Only no longer drops at byte 26, update check avoids the API limit, copied text shared both ways. Live on the emulator; not on a real phone. |
| 2026-12-30 | FE-09 v0.19.1 | tested | TabBridge icon replaces the Flutter logo in the app, tray, shortcuts and setup; simpler drawing below 48 px. v0.19.1 is published. |
| 2026-12-30 | FE-08 v0.19.0 | tested | Share dialog, in-app Update from GitHub releases (SHA-256 checked, FFmpeg reused), thumbnail. Full update on an installed PC not tried yet. v0.18.3 was published on GitHub. |
| 2026-12-30 | Extend review v0.18.3 | tested | A locked Windows, admin prompt, stalled encoder, frozen phone or PC mouse nudge no longer ends the session. Encoder accepted only after a valid frame. Viewer 0.17. Live on an Android 15 emulator with the main screen as source; the Amyuni monitor, a real lock and a real phone are untested |
| 2026-12-30 | INT-04 v0.18.2 | tested | Smoother pointer: Android's acceleration is cancelled, no SurfaceFlinger polling, parked corner for one-jump arrival, height kept on return. Five Codex review rounds, last one clean. Live on an Android 15 emulator, both sides, with click, drag, scroll, typing, rotation. Selene kept rebooting (`2sec_reboot`), so the final build is untested on a real phone |
| 2026-12-29 | INT-04 v0.18.1 | tested | Light and slow pushes failed to cross because a pause at the edge reset the push. Fixed; the pointer now arrives at the same height, and a dropped link resumes while locked. USB dropped several times on selene at 1% battery, cause not confirmed. Retest when charged. |
| 2026-12-29 | INT-04 | tested | Input Only mode (v0.18): UHID over adb, edge crossing, dashboard. Live on selene (Android 13) from both sides, moves and Shift only. Clicks, typing in apps, unplug and other phones still need a hands-on check. User-process hooks; D-10 stays open. No AOA fallback. |
| 2026-12-27 | v0.16 - v0.17 | released | From git and session records: adaptive display, Fit split screen, public GitHub release v0.17.0. Fit split screen not confirmed on SRPPC4. |
| 2026-12-13 | USB viewer 0.2 | tested | Replaced HD reverse forwarding after ADB fatal rejection. Compared Android display pixels with Windows in memory. Four more 1080p launches kept the same ADB server. |
| 2026-12-13 | Native USB prototype | tested | Arc A770 QSV to D3 MediaCodec over USB. 3,607 decoder outputs in 60 s at 1080p, median send-to-ack 16 ms, p95 32 ms. Some launches lost ADB forwarding, so startup retries once on the same serial. No D-09 or codec decision. |
| 2026-12-13 | USB mirror prototype | tested | Chrome on D3 over USB. 720p at 11.4 fps and 1080p at 9.9 fps. Median capture to next request 79 and 94 ms. Primary screen only, outside the D-09 comparison. |
| 2026-12-13 | INT-03 | done | Phase 1 stabilization. Windows and Android debug builds passed, 242 device-free tests passed. Hardware checks are opt-in. D-09 and PI-1 remain open. |
| 2026-09-24 | D-09 gate | analysis | current-host change/rollback matrix: every step mechanically possible, W-3 deviation unquantifiable, 8 items not revertible; no change made |
| 2026-09-22 | D-09 gate | runbook | daily-install path rejected (W-3 unsatisfiable, physical access needed anyway); P0-P6 install runbook written, every phase gated; A-6 open: how W-D09 is operated remotely |
| 2026-09-22 | D-09 gate | methodology | W-4 restated as one adapter for composition/render/capture/output with both candidates pinned; H0 records the adapter LUID and a mismatched run is void; UHD 770 stays enabled, no BIOS change |
| 2026-09-22 | D-09 gate | host prep | E: shrunk 931.5 -> 731.5 GB (exactly 200 GB), 200.001 GB unallocated on disk0; repo bundled off E: first; next gate A-5 firmware |
| 2026-09-22 | D-09 gate | host prep | runbook + read-only baseline script (dry-run on the daily install, scratchpad only); waiting on A-1..A-5 and the owner's install |
| 2026-09-22 | D-09 gate | host approved | VP-002 W-1 (Windows 10 22H2 or 11, OS/IddCx labelled per run), W-6 (archive hash via fetch-adb), W-8 camera optional; still NOT READY: D-09 install, WDK, test cert, prototypes |
| 2026-09-22 | D-09 gate | audited | VP-002 readiness: NOT READY (host, camera, WDK, test cert, prototypes); doc corrections for H0, fixture scope, timing, artefacts, PI-1 |
| 2026-09-22 | D-09 gate | planned | VP-002 written: evidence procedure for M1-A vs M1-B; no thresholds, no decision; blocked on a clean Windows 11 host |
| 2026-09-22 | INT-01 | done | native connection manager + live dashboard; e4813f500601: USB transport, UHID available, AOA noHostDriver, Mode 2 available, no notConnected; verify-full red only on BE-11 (Play Protect, PI-1) — 9d4ad42 |
| 2026-09-22 | BE-09a | done | D-12 usb_connected/transport_failed; q14 events + indices unchanged; header pinned — 2fe4d94 |
| 2026-09-22 | BE-05 | done | AOA-PROBE resolved: FEATURE_USB_ACCESSORY + host WinUSB scan, adb untouched; D3 = NO_HOST_DRIVER — f9865aa |
| 2026-09-22 | BE-11 | done | install/version/remove of a test APK on both devices, left clean; adb runner bound now holds on a wedged child — 9ab6a22 |
| 2026-09-22 | BE-10 | done | poll-based watcher over D-11; USB→usbPresent on real device; mDNS→discoverable via adb's format (no live sighting on this bench) — d5d184e |
| 2026-09-22 | BE-06 | done | in-memory per-serial cache validated against ro.build.id; probe counter proves no re-probe; aoa UNKNOWN pending BE-05 — 00c7718 |
| 2026-09-22 | BE-04 | done | Q-08 T1 open of /dev/uhid as shell; AVAILABLE on both devices; denial is an answer — 4afac61 |
| 2026-09-22 | BE-03 | done | physical wm size/density, never the override; matched against adb on both devices — 1927a93 |
| 2026-09-22 | BE-02 | done | adb state → Authorisation; unauthorised is an answer; checked on USB + Wi-Fi devices — ac5a13f |
| 2026-09-22 | BE-01 | done | device enumeration over bundled adb; verified on 2 attached devices — 91f8dfa |
| 2026-09-22 | INT-01a | done | D-11 JSON boundary, both directions; ownership tested — 643a31a |
| 2026-09-22 | FE-07 | done | system tray; close hides (M-11); tray_manager+window_manager, both MIT per D-01 |
| 2026-09-22 | FE-06 | done | settings shell; R-16 guarded by render, wording and source scans |
| 2026-09-22 | FE-05 | done | resolution dropdown; no free w/h path, guarded structurally; inert under D-09 |
| 2026-09-22 | FE-04 | done | one distinct message per UnavailabilityReason; wording pinned by tests |
| 2026-09-22 | FE-03 | done | connection status; paired-but-unreachable reads distinctly from disconnected |
| 2026-09-22 | FE-02 | done | device card + list + empty state, wired into the shell |
| 2026-09-22 | ADB-BIN | done | platform-tools 36.0.0 pinned + fetched + verified; NOTICE ships with the package |
| 2026-09-22 | BE-09 | done | connection state machine from the q14 event table; R-07 state distinct from revoked; N5 tags |
| 2026-09-22 | FE-01 | done | app shell, seeded theme, rail navigation; colour/TextStyle guard over all of lib — fa08e72 |
| 2026-09-22 | BE-08 | done | ADR §5 derivation, 288 combos vs an independent reimplementation; no persisted field |
| 2026-09-22 | BE-07 | done | D-05 path selection, native+pure; all 72 combos tested; header indices pinned |
| 2026-09-22 | GATES | done | UI-STACK getx dropped + AGENT.md corrected; ADB-INT bundle adb.exe; REASONS +3 values (345e523) |
| 2026-09-22 | INT-02 | done | R-17/D-08 guard reads lib/, fails on FFI outside lib/platform — 2d158f6 |
| 2026-09-22 | BE-12 | done | native aspect-locked resolution options; native geometry passed through verbatim — dbeb8ff |
| 2026-09-22 | SH-04 | done | channel schema, header+Dart pinned by a parsing test; EPIC-01 closed — f2acf59 |
| 2026-09-22 | SH-03 | done | DeviceIdentity + DisplayMetrics, map round-trip, typed boundary errors — 53ea275 |
| 2026-09-22 | SH-02 | done | UnavailabilityReason, five values; the three D-05 cases pinned distinct — 408e21a |
| 2026-09-22 | SH-01 | done | five connection axis types, ADR §5 verbatim; a-e = c4ba1f7 4c1aba3 79917b7 10bdd06 c9f8b98 |
| 2026-09-22 | OPS-04 | done | verify.ps1 + verify-full.ps1 — 167e713 |
| 2026-09-22 | OPS-03 | done | native DLL boundary, Dart FFI probe — aa5a005 |
| 2026-09-22 | MODE | done | guided -> **auto**; applies from SH-01 onward |
| 2026-09-21 | OPS-01 | done | 2 free OpenCode models added at tier local |
| 2026-09-21 | OPS-02 | done | Flutter workspace, windows+android, FVM 3.44.8 — b24990c |
| 2026-09-21 | DECOMP | done | partial decomposition: 32 tasks, gated work excluded |
| 2026-09-21 | VP-001 | ready | clean-host V1/V2a/V2b procedure written; not executed |
| 2026-09-21 | VR-002 | done | P1.1: AOAv2 confirmed on D3; O2 resolved; accessory iface is MTP not WinUSB |
| 2026-09-21 | VR-001 | done | Phase 0 harness + P1.3 read-only WCID probe; MS OS desc found on D3 |
| 2026-09-21 | ADR | accepted | D-01,03,05,06,07,08 decided; D-09/D-10 open; docs updated |
| 2026-09-21 | ADR | done | ADR + validation plan written; docs layered; 8 decisions open |
| 2026-09-21 | Q-12/13/14 | done | Mode 1 renderer options, AOA-on-Windows risk, factored state model. **Research closed** |
| 2026-09-21 | Q-10/Q-11 | done | headless Mode 2 confirmed via scrcpy; reboot state machine; raised Q-12/13/14 |
| 2026-09-21 | Q-08/Q-09 | done | UHID floor is OEM-policy not version; app audit; raised Q-10, Q-11 |
| 2026-09-21 | Q-06/Q-07 | done | licensing matrix + input matrix analysed; raised Q-08, Q-09 |
| 2026-09-21 | Q-01 | done | Mode 1 + Mode 2 architecture analysed; raised Q-06, Q-07 |
| 2026-09-21 | DOCS | done | BRD saved verbatim; PRD written from it |
| 2026-09-21 | INIT | done | project initialized, harness v2.0.0 |

## Blockers

| what | blocked on |
|---|---|
| SRS non-functional numbers (N-01..N-09) | hardware sweep M1-M9 |
| V1/V2a | clean Windows 11 host - product owner |
| V2b | EV certificate + Partner Center - product owner |
| display layer build | **D-09** frame path (VDD/DDA vs own IddCx/swapchain) |
| elevated-window input | **D-10** user process vs SYSTEM service |
| gated implementation (Mode 1 frames, Mode 2 capture, transport, codec) | D-09, D-10, Q-03, Q-05 - see tasks.md |
| BE-01 done-when (a device attached) | HW sweep - the adb question itself is closed |

## Loop counter

| feature | times returned to idea flow |
|---|---|

At 3 loops, stop and rethink the idea.

## Rolled-up history

_nothing yet_
