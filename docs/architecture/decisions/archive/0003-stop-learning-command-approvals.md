# Decision 0003 — Stop learning command approvals

**Status:** Superseded by Decision 0006 (2026-12-27).

**Current architecture:** `permissions` and `autoMode` in [`settings.json`](../../../../settings.json).

**TL;DR.** In the context of auto-approving shell commands, facing an allowlist that had widened itself to system directories, we chose to stop learning approvals and keep a short hand-edited list, accepting more permission checks.

## Context

`pipe-stage-permissions.sh` approves a command when every stage matches an allowlist. `pipe-stage-learn.sh` added to that list, `approved-patterns.json`, after any unlisted command ran. It assumed that a command only ran because the user had approved it.

In auto mode that assumption failed, because commands also ran without a prompt. The hook learned the whole parent directory each time, so the list came to include `/bin/*`, `/private/*` and `//*`. A command such as `/bin/rm` then matched, and the hook approved it.

## Decision

1. `pipe-stage-learn.sh` was unregistered, and the permission hook stopped recording commands for it.
2. `approved-patterns.json` was cut to build outputs and toolchains of specific projects.
3. The list is edited by hand from now on.

## Alternatives considered

- **Learn only outside auto mode** — rejected because the hook would still have widened each approval to a whole directory.
- **Prune the list and keep learning** — rejected because it would have grown back.

## Consequences

- Unlisted commands go through the normal permission flow, so some that used to pass silently are now checked.
- Adding a tool directory takes a manual edit.

## Walk-back options

- **If the checks become a nuisance** — add the specific directory to `approved-patterns.json`.
