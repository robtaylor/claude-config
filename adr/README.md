# ~/.claude ADRs

Architectural decision records for the global Claude Code setup
(`~/.claude/`). Captures the *why* behind non-obvious design choices in
hooks, scripts, agents, plugins, and conventions that live here.

This is the same discipline the per-project repos use (e.g. `docs/adr/`
in apitronix-semiconductor projects, jacquard's `docs/adr/`), scoped to
the cross-cutting personal tooling instead.

## When to add one

Whenever you make a non-trivial choice that future-you (or future Claude
sessions) would want to understand the reasoning behind. Examples that
qualify:

- Picking one tool/scheduler/format over another for a hook or script.
- Choosing where to install a long-running service.
- Adopting a multi-piece convention across hook + script + state files.
- Deciding *not* to do something obvious-looking.

Skip ADRs for purely mechanical changes (renaming a file, fixing a
typo, bumping a dependency).

## Format

Numbered (`0001-...md`, `0002-...md`), structured as:

```
# ADR NNNN — Short title

**Status:** Accepted (YYYY-MM-DD).

## Context

What was the situation? What constraint forced a decision?

## Decision

What we chose, with enough specificity to act on.

## Consequences

What this buys us, what it costs us, and what would trigger a
walk-back.

## Links

Cross-references to related files, docs, related ADRs.
```

When scope expands, amend the `Status:` line in place rather than
silently rewriting the body:

```
**Status:** Accepted (2026-05-05). Scope expanded 2026-09-01 — <reason>.
```

Never delete an accepted ADR. If superseded, add a new ADR that
references the old one and update the old one's `Status:` to
`Superseded by ADR NNNN (YYYY-MM-DD)`.

## Index

| ADR  | Title                | Status                |
| ---- | -------------------- | --------------------- |
| 0001 | [PR-watch system](0001-pr-watch-system.md) | Accepted 2026-05-05 |
