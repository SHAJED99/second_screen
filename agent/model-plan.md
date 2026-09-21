---
generated: 2026-09-21
harness: 2.0.0
source: harness/routing.md + agent/models.md
---

# Model plan

A cache. `agent/models.md` is the truth — if that file is newer than
`generated:` above, re-plan before using this.

| task | tier | model | provider | locked |
|---|---|---|---|---|
| idea / feasibility | high | opus | claude-code | |
| PRD / SRS / architecture | high | opus | claude-code | |
| define contracts | high | opus | claude-code | |
| decompose into tasks | mid | sonnet | claude-code | |
| write code | mid | sonnet | claude-code | |
| write tests | mid | sonnet | claude-code | |
| debug (after 2 fails) | high | opus | claude-code | |
| review / refactor | mid | sonnet | claude-code | |
| commit messages | low | haiku | claude-code | |
| doc formatting | low | haiku | claude-code | |
| summaries / rollups | low | haiku | claude-code | |

fallback: mid → local when unavailable · mid → high on repeated failure
unresolved: none

Set `locked: yes` on a row to protect a manual choice from regeneration.
