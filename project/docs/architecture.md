---
updated: 2026-09-21
status: draft
---

# Architecture — TabBridge

## Shape

```mermaid
flowchart LR
  U[User] --> FE[Frontend]
  FE -->|HTTP| BE[Backend]
  BE --> DB[(Database)]
```

## Stacks

| stack | path | responsibility |
|---|---|---|

## Data flow

| step | where | note |
|---|---|---|

## Contracts

The seam between stacks. Defined in `project/shared/contracts/`, indexed in
`agent/memory/map/contracts.md`. Both sides build against these, never
against each other's code.

## Decisions

Recorded in `agent/memory/knowledge/decisions.md` — not here.
