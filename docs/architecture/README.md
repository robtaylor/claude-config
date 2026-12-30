# Architecture

The current design of the global Claude Code setup (`~/.claude/`), by area. Each area is a **reference** doc: what the code does today, present tense, no rationale and no dead history. The *why* behind each choice lives in the [decision records](decisions/README.md), linked from the section it explains. The *not-yet-built* work lives in each doc's Implementation status section and in [plans](../plans/).

If you're an agent or a new reader, start here: this page maps every area to its current-state doc and the decisions behind it.

| Area | Reference | Decisions behind it |
|---|---|---|
| PR and CI watch | [PR_WATCH.md](../../PR_WATCH.md) | [0001](decisions/0001-pr-watch-system.md), [0004](decisions/0004-wait-for-pr-checks-by-event-not-polling.md) |
| Command approval | `permissions` and `autoMode` in [settings.json](../../settings.json), [destructive-commands.md](../../rules/destructive-commands.md) | [0006](decisions/0006-remove-the-command-approval-hook.md) |
| Compaction handoff | [compaction-handoff.md](compaction-handoff.md) | [0007](decisions/0007-write-a-handoff-before-compaction-and-reread-it-after.md) |
| Delegation to subagents | [proactive-delegation.md](../../rules/proactive-delegation.md) | [0002](decisions/0002-rely-on-built-in-agents-keep-only-critic-and-aegis.md) |

Topic guides that aren't areas of this setup (`C_CPP_DEBUGGING.md`, `GPU_PROFILING.md`, `FORKED_DEPS_WORKFLOW.md`, `PROSE_STYLE.md`) stay at the top level.
