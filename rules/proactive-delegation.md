# Delegation

Delegate when it buys something: independent work that can run in parallel,
or a broad search whose file dumps would otherwise fill the main context.
Do focused reads, edits and lookups directly.

| Work | Agent |
|------|-------|
| Broad codebase search | scout |
| External research | oracle |
| Bug investigation | sleuth / debug-agent |
| Large multi-file implementation | kraken |
| Running and fixing tests | arbiter / atlas |

When several independent tasks arrive together, run their agents in
parallel. A subagent working in another repo must read that repo's
scaffolding (`repo-scaffolding-check.md`).
