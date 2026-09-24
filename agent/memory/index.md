---
updated: 2026-09-21
harness_version: 2.1.0
---

# Memory index

The only memory file loaded every session. Everything else is read on demand.

```
memory/
├── state/          changes every session — live
│   ├── progress.md     date | task | status | note
│   ├── tasks.md        task tree + task blocks
│   ├── questions.md    open asks waiting on the human
│   └── status.json     dashboard data source
│
├── knowledge/      changes slowly — high reuse, survives /migrate
│   ├── decisions.md    date | choice | why | rejected
│   ├── fixes.md        symptom | root cause | fix | file
│   ├── gotchas.md      environment traps
│   └── glossary.md     project terms, one line each
│
└── map/            generated — never hand-edit, rebuild with /sync-map
    ├── contracts.md    id | signature | status | file
    ├── features.md     feature | status | entry files | tests
    ├── api.md          endpoint | method | request | response
    └── modules.md      module | responsibility | path
```

## Trust

| layer | written by | trust |
|---|---|---|
| `state/` | agent, every session | live |
| `knowledge/` | agent, on approval | permanent |
| `map/` | `/sync-map` | only if its `commit:` is HEAD |

## Which file when

| event | writes |
|---|---|
| task done | `state/progress.md`, `state/tasks.md` |
| bug fixed | `knowledge/fixes.md` |
| choice made | `knowledge/decisions.md` |
| feature shipped | `map/features.md`, `map/api.md` |
| blocked | `state/questions.md` |
| new term | `knowledge/glossary.md` |

## Housekeeping

`progress.md` keeps the last 10 sessions; older entries roll into a dated
summary at the bottom. Any file over ~200 lines splits.
