# Decision 0005 — Leave destructive commands to the permission flow

**Status:** Superseded by Decision 0006 (2026-12-27).

**Current architecture:** `permissions` and `autoMode` in [`settings.json`](../../../../settings.json).

**TL;DR.** In the context of auto-approving shell commands, facing broad allowlist entries that covered destructive commands too, we chose to scan for those commands first and make no decision on them, accepting some needless permission checks.

## Context

The hook approves compound commands when each stage starts with a prefix from the `allow` list in `settings.json`. That list has entries as broad as `git`, `find`, `xargs` and `env`, so the hook approved commands such as `cd x && git reset --hard` and `ls | xargs rm -rf`. It also read only the first line of each stage, so a later line was never checked.

`rules/destructive-commands.md` says to confirm these commands, but lets agents run them in worktrees they created.

## Decision

1. Before any matching, the hook scans the whole command for the commands that the rule lists and their forced variants, and for wrappers such as `xargs`. On a match it makes no decision.
2. The normal permission flow then decides, including whether the worktree exception applies.
3. `pipe-stage-permissions.test.sh` records the expected decisions.
4. The retired `pipe-stage-learn.sh` was deleted.

## Alternatives considered

- **Narrow the `allow` list** — rejected because harmless uses of `git` and `find` in pipelines would have needed checks too.
- **Approve destructive commands inside a worktree** — rejected because the hook can't tell who created a worktree, or which paths a command will reach.

## Consequences

- Text that only mentions a listed command, such as a commit message, also goes through the normal flow.
- Interpreters such as `python3` and `node` are still approved, whatever their scripts do.
- A later line with an unlisted command that isn't destructive is still not checked.
- The list in the hook has to be kept in step with the rule by hand.

## Walk-back options

- **If the extra checks become a nuisance** — remove the pattern responsible from `NEVER_AUTO_ALLOW`.
