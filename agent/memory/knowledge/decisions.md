---
updated: 2026-09-22
tags: [decision]
---

# Decisions

One row per decision. This is where the "why" lives, so the other files can
stay terse.

| date | choice | why | rejected |
|---|---|---|---|
| 2026-09-22 | D-11: structured native data crosses as UTF-8 JSON; native allocates, Dart frees; NULL means failure | BE-01 is the first task carrying variable-length structured data, and the packed-int ABI cannot hold it. JSON is SH-04's schema on the wire rather than a second schema, and keeps `flutter test` able to drive the boundary — which is how every native task so far was verified | index-based accessors (chatty, no allocation contract); a real Flutter MethodChannel (needs the runner, so unit tests could not exercise it) |
| 2026-09-22 | ADB-BIN 1: pin Platform-Tools **36.0.0** (build 13206524) | the version the hardware sweep ran on (validation E3), so VR-001/VR-002's AOA and WinUSB findings describe the adb we ship; a different pin would quietly invalidate that evidence | "latest"; 37.0.1, the only version in Google's current manifest |
| 2026-09-22 | ADB-BIN 2: fetch at build time, verify twice, never commit the binary | a 7 MB binary in git bloats every clone forever; versioned archive URLs are immutable, so sha256 is a real pin. Archive hash AND the extracted adb's own version string are both checked, because "we downloaded something" is not "we downloaded the pin" | committing adb.exe; fetching "latest"; trusting the download unverified |
| 2026-09-22 | ADB-BIN 3: NOTICE installed beside the executable | Apache-2.0 requires the notice to travel with the redistributed binary; a file that exists only in the repo does not reach the user | a repo-only NOTICE; burying it in an About dialog |
| 2026-09-22 | UI-STACK: getx_mvc template dropped; project/flutter/AGENT.md corrected | the template was a generic /init copy assuming an HTTP/API app — dio, dotenv and HttpRepository have no role in a desktop controller, and its layout contradicted the task contracts already implemented | adopting the 11-package template; adopting a reduced subset |
| 2026-09-22 | ADB-INT: bundle Android Platform Tools adb.exe with TabBridge | no user-visible ADB prerequisite; adb is Apache-2.0 so shipping it is permitted under D-01; isolated behind one resolver so it can be replaced | requiring adb on PATH; implementing the ADB wire protocol directly |
| 2026-09-22 | REASONS: UnavailabilityReason extended by aoaUnsupported, usbRequired, capabilitiesUnknown | BE-07 and BE-08 cannot state a reason for three reachable states with the original five; D-05 binds the UI to say *why*, so collapsing them into an unrelated value would break R-06 | collapsing into existing values; leaving BE-07/BE-08 unable to report |
| 2026-09-21 | harness v2.0.0 adopted | reusable agent setup | hand-rolled CLAUDE.md |
| 2026-09-21 | project name TabBridge | named in the BRD; repo folder stays second_screen | second_screen as product name |
| 2026-09-21 | one stack: flutter, covering both Windows desktop and Android | single codebase for both endpoints; BRD 14 builds on an existing Flutter ADB/scrcpy workflow | separate native Windows stack (no harness stack exists; revisit under Q-02) |
| 2026-09-21 | Windows Display Settings owns monitor arrangement; TabBridge owns only resolution | BRD 13/20 — avoids duplicating Windows functionality | custom arrangement UI |
| 2026-09-21 | OpenCode free models enter at tier `local`, provider `static` | free 1M-context fallbacks for code/test/review without displacing Claude from any primary slot; OpenCode is a CLI, not a probeable endpoint | tiering them high/mid (would compete with Claude); tier `?` (excluded from routing, no benefit) |
| 2026-09-21 | research closed; evidence frozen in project/docs/research/ | 12 docs answered everything answerable from documentation; the rest needs hardware or a product call | continuing to research |
| 2026-09-21 | ADR written as *proposed*, not frozen | 8 decisions (D-01..D-08) are the product owner's; deciding them silently would bury the trade-offs | picking defaults and moving on |
| 2026-09-21 | SRS left intentionally empty | every `done when` becomes a task test; guessed numbers would harden into false pass/fail criteria | filling plausible placeholder values |
| 2026-09-21 | one merged hardware sweep, not four spikes | Q-08/10/12/13 checks all need the same devices in the same session | four separate spike tasks |
| 2026-09-21 | D-01 closed-source, proprietary | moat + clean revenue model | open-source (would have given free SignPath signing and forkable GPL prior art) |
| 2026-09-21 | D-05 runtime capability probing | UHID availability is OEM SELinux policy, so no device list can be honest | fixed OEM/device support list |
| 2026-09-21 | D-02/D-04 no OEM list; USB-only fallback acceptable | follows from D-05 | promising universal Android compatibility |
| 2026-09-21 | D-03 no minimum Android version | platform needs surface as runtime capabilities | inventing a version floor |
| 2026-09-21 | D-06 renderer APK auto-installed over ADB | removes the unproven headless render path from the critical path | R3 pushed app_process renderer (inferred, never demonstrated) |
| 2026-09-21 | D-07 build both UHID and AOA | only config immune to both OEM policy and reboot | UHID only (strands devices), AOA only (no wireless) |
| 2026-09-21 | D-08 Flutter for UI, native for OS-level work | driver, encoder, hooks and libusb cannot be Dart | Flutter-everything; native shell with no Flutter |
| 2026-09-21 | transport and codec deliberately NOT frozen | both are measurement-gated; a paper choice would not survive hardware | deciding them with the rest |
| 2026-09-21 | OWNED_BY_OTHER recorded as PROPOSED only (P-CAP-1), ADR left unamended | CF-5 is confirmed on one device in one contaminated environment; not enough to change an accepted decision | amending ADR D-05 now |
| 2026-09-22 | AOA-PROBE: probe AOA without stopping adb — device half = FEATURE_USB_ACCESSORY over adb shell; host half = WinUSB on the accessory interface (driver store + device nodes); NO_HOST_DRIVER only on established absence; Wi-Fi → UNKNOWN; no AVAILABLE before R-18; CF-5 ownership not represented | stopping adb disrupts every device (N4); product owner decision | adb kill-server + GET_PROTOCOL at runtime; OWNED_BY_OTHER; SDK-version inference |
| 2026-09-22 | D-09 host: the existing physical PC, with a fresh minimal Windows 10 22H2 or 11 install on separate storage; Arc A770 sole GPU; daily installation untouched; camera optional | 19045 provides IddCx 1.5, meeting both candidates' declared minimums; the daily install is contaminated; product owner decision | a new Windows 11 machine as the only option; cleaning the daily install |
| 2026-09-22 | D-12 (INT-TRANSPORT): add `usb_connected` + `transport_failed` to the q14 event set; an authorised live adb USB link is the provisional `USB` session | q14's table omitted the diagram's channel-up/failed edges, stranding USB at CONNECTING; product owner chose option (a) | adb link as transport outside the event machine; blocking INT-01 on Q-03 |
| 2026-09-25 | harness 2.0.0 → 2.1.0 | fixes vanishing-command and serve.py bugs; /init and /status renamed to /init-app and /project-status (built-in clash); adds /decompose | staying on 2.0.0 |
| 2026-12-29 | INT-04: Input Only runs in the shipped Python sender with user-process hooks | reuses the released session and packaging; owner asked for the mode | native DLL now (no shipping path yet); SYSTEM service (D-10, still open) |
| 2026-12-31 | Clipboard sharing uses an `app_process` helper from the viewer APK, on by default with a switch | the adb shell may use the clipboard in the background, an app may not; owner asked for it | keyboard app or accessibility service (extra permissions) |
