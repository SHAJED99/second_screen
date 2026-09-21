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
