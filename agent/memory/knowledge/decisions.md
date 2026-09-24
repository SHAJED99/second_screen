---
updated: 2026-09-21
tags: [decision]
---

# Decisions

One row per decision. This is where the "why" lives, so the other files can
stay terse.

| date | choice | why | rejected |
|---|---|---|---|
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
| 2026-09-25 | harness 2.0.0 → 2.1.0 | fixes vanishing-command and serve.py bugs; /init and /status renamed to /init-app and /project-status (built-in clash); adds /decompose | staying on 2.0.0 |
