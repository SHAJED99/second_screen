# TabBridge

Use an Android phone or tablet as a Windows second display, and drive Android with the Windows mouse and keyboard by crossing the screen edge.

## Where everything is

```
AGENT.md  (you are here)
│
├── harness/                    pinned submodule, v2.1.0
│                               changes go through the scope question
│   ├── modes.md                auto · guided · strict + safety floor
│   ├── workflow.md             main flow + idea flow
│   ├── conventions.md          code + doc style
│   ├── ask-format.md           how to ask a question
│   ├── decompose.md            contract-first task trees
│   ├── routing.md              task → model tier
│   ├── skills/karpathy-guidelines/SKILL.md
│   └── stacks/<stack>/         SKILL.md · packages · widgets · gotchas
│
├── agent/                      state, read as needed
│   ├── mode.md                 ← current mode
│   ├── model-plan.md           task → model
│   ├── memory/index.md         ← map of all memory
│   └── memory/state/status.json  written at the end of each task
│
└── project/docs/               what we are building
    ├── idea.md → PRD.md → SRS.md
    ├── design.md
    ├── architecture.md
    ├── development.md      build, test, release
    └── user-guide.md
```

## Load order

```
1. harness/  (main, or branch project/<name>)   base rules
2. this file                                    project-specific, wins
```

## Read first, every session

@harness/modes.md
@harness/conventions.md
@harness/skills/karpathy-guidelines/SKILL.md
@agent/mode.md
@agent/memory/index.md

Everything else is read on demand.

## Stacks

| stack | path | build | test |
|---|---|---|---|
| flutter | `project/flutter/` | see its AGENT.md | see its AGENT.md |

Working inside a stack folder? Read that folder's `AGENT.md` too.

## Hard rules

- Never edit `harness/` without asking scope first — `harness/docs/branch-model.md`
- Never `git push --force`, delete remote branches, or rewrite pushed history
- Never commit `.env` or any secret
- Anything not covered by `project/docs/` → ask, in every mode
- One task, one branch, one commit
- `agent/memory/map/` is generated — never hand-edit it

## Commands

`/init-app` `/adopt` `/migrate` `/next-task` `/project-status` `/mode` `/refresh-models`
`/sync-map` `/upgrade-harness` `/decompose` — see `harness/commands/`.

## Dashboard

Not built yet — `serve.py` is ready, `agent/dashboard.html` is not.

```powershell
python harness\scripts\serve.py
```

## Health check

```powershell
python harness\scripts\doctor.py --fix
```
