# Compaction handoff

*Reference: the current design as it stands in the code. The why lives in the decision records linked from each section. Present tense means "true today". If a claim here is stale, the code moved and this doc didn't.*

When a session nears auto-compaction, a hook asks Claude to write a handoff. After any compaction, the same hook tells Claude to reread the handoff, if there is one, and check for lost context. The session continues throughout. Rationale: [Decision 0007](decisions/0007-write-a-handoff-before-compaction-and-reread-it-after.md).

## Context usage

Hooks don't receive current context usage, but the status line does. [`scripts/status.py`](../../scripts/status.py) works out how many tokens are left in the auto-compact window and saves the count to `/tmp/claude/context-left-<session>` on each refresh.

Auto-compaction triggers about 33K tokens before that window is full (`COMPACTION_RESERVE`). The hook asks for a handoff 50K tokens before that (`HANDOFF_HEADROOM`), which is about 317K tokens with the default 400K window. The saved count lags by a response and leaves out the newest tool results, so part of the headroom can already be gone.

## The hook

[`hooks/compaction-handoff.py`](../../hooks/compaction-handoff.py) is registered for three events in [`settings.json`](../../settings.json):

| Event | What it does |
|---|---|
| `PostToolUse` | Within the headroom, adds the request next to the tool result, so long turns are covered. Also records the path of any handoff written with a file tool: a file ending in `handoff.md`, or one directly in a `handoffs/` directory |
| `Stop` | Within the headroom, blocks the stop with the same request |
| `SessionStart`, matcher `compact` | Names the session's handoffs and tells Claude to reread the one for its thread, check the summary against the repo, and search the transcript for anything missing |

Both messages point to [`rules/compaction-handoff.md`](../../rules/compaction-handoff.md), which is loaded in every session and tells Claude to follow them.

The request is made once per compaction cycle. `/tmp/claude/handoff-requested-<session>` marks it as made, and the `SessionStart` step removes the marker. Subagent events are ignored.

`/tmp/claude/handoffs-<session>` holds the recorded paths. It outlives the compaction, so a later one still names a handoff that wasn't updated since.

## Constraints

- Sessions without a status line, such as `claude -p`, save no usage, so no handoff is requested.
- `COMPACTION_RESERVE` is measured, not documented, so a Claude Code update can change it.
- If one step uses up the whole headroom, compaction happens without a handoff.
- With a window near the 100K minimum, a session starts within the headroom, so the request comes straight away.
- A handoff written through Bash isn't recorded, so the message after compaction doesn't name it.

## Implementation status

**Implemented:** everything described above. Nothing is deferred.

## Decisions behind this

- [Decision 0007 — Write a handoff before compaction and reread it after](decisions/0007-write-a-handoff-before-compaction-and-reread-it-after.md)
