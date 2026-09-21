# TabBridge

Use an Android phone or tablet as a Windows second display, and drive Android with the Windows mouse and keyboard by crossing the screen edge.

## Working on this

This project is driven by the harness in `harness/` — read `AGENT.md`
first, then:

```powershell
python harness\scripts\doctor.py --fix
```

Open Claude Code in this directory and type `/` for the commands.

| what | where |
|---|---|
| rules for the agent | `AGENT.md` |
| requirements, design | `project/docs/` |
| code | `project/<stack>/` |
| progress, tasks, decisions | `agent/memory/` |

## Stacks

| stack | path | targets |
|---|---|---|
| flutter | `project/flutter/` | Windows desktop (controller) + Android (client) |

