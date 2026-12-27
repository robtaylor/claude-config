# Decision 0006 — Remove the command approval hook

**Status:** Accepted (2026-12-27).

**Current architecture:** `permissions` and `autoMode` in [`settings.json`](../../../settings.json).

**TL;DR.** In the context of approving shell commands, facing a hook that duplicated Claude Code's own checks and bypassed auto mode's review, we chose to remove it, accepting more classifier reviews and, outside auto mode, more prompts.

## Context

`pipe-stage-permissions.sh` was written when Claude Code asked for permission for any multi-part Bash command. By the time of this decision, Claude Code split such commands itself and checked each part, and it ran read-only commands without asking.

Almost all sessions ran in auto mode, where a classifier reviews commands. The hook's approval skipped that review. Decisions 0003 and 0005 had narrowed what it approved, but reviews kept finding commands that got past it, and it still approved any `python3` or `node` script.

## Decision

1. The hook, its test and `approved-patterns.json` were deleted.
2. The top-level `allow` list in `settings.json` was deleted. Only the hook read it.
3. Command approval was left to Claude Code: the `permissions.deny` rules and auto mode.

This supersedes Decisions 0003 and 0005.

## Alternatives considered

- **Keep the hardened hook** — rejected because it was a second shell parser to maintain, and any mistake in it skipped a safety check.
- **Move the list to `permissions.allow`** — rejected because its entries were as broad as `git` and `python3`, and auto mode didn't need them.

## Consequences

- There is no second shell parser to maintain, and no hook approval that skips auto mode's review.
- More commands go to the classifier. The effect on speed wasn't measured.
- Sessions outside auto mode ask more often.

## Walk-back options

- **If prompts or blocks become a nuisance** — add narrow rules to `permissions.allow`.
