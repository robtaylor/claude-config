# Decision 0007 — Write a handoff before compaction and reread it after

**Status:** Accepted (2026-12-30).

**Current architecture:** [Compaction handoff](../compaction-handoff.md).

**TL;DR.** In the context of long sessions, facing the loss of detail when context is compacted, we chose to have hooks request a handoff before compaction and a reread after it, accepting some context spent on both.

## Context

Auto-compaction replaced the conversation with a summary, and there was no check on what the summary had dropped. A Stop hook, `auto-handoff-stop.py`, was meant to ask for a handoff at 85% context. It had stopped working: it read a percentage file that `status.py` no longer wrote, and it let the session continue when the file was missing.

Hooks received no context usage, and no hook could run `/clear` or start a new interactive session. Recorded auto-compactions started at about 67K tokens with a 100K window, 367K with 400K and 967K with 1M, so the trigger was a fixed 33K tokens or so before the window was full.

## Decision

1. Request a handoff about 30K tokens before compaction, once per compaction cycle, from both `PostToolUse` and `Stop`.
2. Let compaction go ahead, then have a `SessionStart` hook tell Claude to reread the handoff and check for gaps. It runs after every compaction, including a manual `/compact` with no handoff.
3. Pass usage from the status line to the hook through a file.
4. Back the hook's messages with a rule file. In live tests, Claude sometimes ignored the messages on their own, taking them for text injected by a tool result.

## Alternatives considered

- **Request at a fixed percentage, such as the old 85%** — rejected because a live test with a 100K window compacted before reaching it.
- **Hand off to a fresh session instead of compacting** — rejected because no hook could clear the session, so each handoff would have needed the user to step in.
- **Block compaction with a `PreCompact` hook until a handoff existed** — rejected because blocking didn't make Claude take a turn, and blocking a compaction that was recovering from a context-limit error made the request fail.
- **Generate the handoff from the transcript in a `PreCompact` script** — rejected because a script couldn't judge which decisions and gotchas mattered.
- **Read usage from the transcript** — rejected because its format wasn't documented.

## Consequences

- Detail that the summary drops survives in a file, and Claude is told to check for it.
- Each cycle spends context on writing and rereading the handoff.
- The request depends on the status line running.

## Walk-back options

- **If compaction often arrives before the handoff is finished** — raise `HANDOFF_HEADROOM`.
- **If hooks start receiving context usage** — read it directly and drop the file.
- **If the reread rarely finds anything missing** — remove the hook's three entries from `settings.json`.
