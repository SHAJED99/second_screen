---
updated: 2026-09-21
---

# Models

Inventory of what is actually available. `tier` drives routing
(`harness/routing.md`); a model with `tier: ?` is excluded until
you assign one.

| model | provider | tier | context | cost | status | notes |
|---|---|---|---|---|---|---|
| opus | claude-code | high | 200k | $$$ | ok | architecture, hard debugging |
| sonnet | claude-code | mid | 200k | $$ | ok | default coding |
| haiku | claude-code | low | 200k | $ | ok | summaries, commits |

Regenerate with `/refresh-models`. Judgment fields (tier,
cost, notes) are never overwritten.
