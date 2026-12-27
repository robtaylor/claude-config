# Decision 0002 — Rely on built-in agents, keep only critic and aegis

**Status:** Accepted (2026-12-27).

**Current architecture:** [Delegation](../../../rules/proactive-delegation.md).

**TL;DR.** In the context of delegating work to subagents, facing a set of custom agents that had gone stale unnoticed, we chose to keep two and use Claude Code's built-in agents for the rest, accepting the loss of some fixed workflows.

## Context

`~/.claude/agents/` held 26 custom agents. A prompt audit on 2026-12-27 found that 16 of them called `rp-cli`, which wasn't installed, and that others ran scripts or loaded skills that no longer existed. The `/build` skill, which chained several of them, had been broken in the same way.

Session transcripts going back to 2026-10-18 showed roughly how often each agent was started: `general-purpose` 737 times, `critic` 194, `scout` 32, `kraken` 17, `oracle` 15 and `aegis` 8. No other custom agent had been started, and `/build` hadn't been used.

## Decision

1. `critic` and `aegis` stayed. Both are reviewers with a fixed job, and both were in use.
2. The other custom agents and the `/build` skill were removed.
3. The delegation and model-selection rules stopped sending work to named agents, apart from those two.

## Alternatives considered

- **Repair and keep them all** — rejected because the repairs had just been made and usage still gave no reason to maintain unused agents.
- **Keep `scout`, `oracle` and `kraken` too** — rejected because the built-in `Explore` and `general-purpose` agents covered the same work. `oracle` also had no tool for fetching pages.

## Consequences

- There are far fewer prompts to keep in step with the installed tools.
- `kraken`'s test-first workflow and resumable checkpoints are gone. They have to be asked for.
- The choice rests on usage counts and on reading the prompts. Nobody compared the agents' results side by side.

## Walk-back options

- **If a removed agent is missed** — restore its file from git history, at commit `cdaf520`, where its tool references had been repaired.
- **If test-first work is wanted everywhere** — add a line to `CLAUDE.md` rather than restoring `kraken`.
