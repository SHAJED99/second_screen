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

## Verifying

```powershell
.\verify.ps1        # analyze + tests
.\verify-full.ps1   # analyze + Windows build + tests
```

Use **`verify-full.ps1` on a clean checkout**: the native boundary test loads
`tabbridge_native.dll` from the Windows build output, and that does not exist
until Windows has been built. The test fails rather than skipping when the
library is missing, so a broken boundary cannot pass silently.

Both run from any working directory and use `fvm flutter` only.

## Stacks

| stack | path | targets |
|---|---|---|
| flutter | `project/flutter/` | Windows desktop (controller) + Android (client) |
| native (Windows) | `project/native/windows/` | C ABI boundary — see `project/native/README.md` |

