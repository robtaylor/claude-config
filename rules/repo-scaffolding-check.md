# Repo Scaffolding Check

Before implementing or refactoring in a repository, discover and read its
in-repo scaffolding, then follow its conventions instead of inventing your own.

**Why this needs to be explicit:** a subagent does NOT auto-load the `CLAUDE.md`
of a directory other than the session root. When an agent (kraken, spark,
phoenix, architect, …) works in a repo that isn't the session's primary project
— a sibling repo, a vendored dep, a cloned upstream — it gets none of that
repo's guidance unless it reads it deliberately. Skipping this is how changes
land out-of-idiom (wrong build target, wrong test pattern, ignored decisions).

## When
- At the start of any implementation/refactor task, as soon as you know which
  repo/dir you'll edit.
- Again whenever you start editing a *different* repo than the session root.

## What to read first — before writing code
1. **Root guidance** in the target repo: `CLAUDE.md`, `AGENTS.md`,
   `.cursor/rules`/`.cursorrules`, `CONTRIBUTING.md`, `README.md` — plus any
   nested `CLAUDE.md` closer to the files you'll touch.
2. **Architecture & decisions**: `docs/architecture/README.md` (the area map),
   the area docs it links (what the code does now), and the decision records in
   `docs/architecture/decisions/` (the source of truth for *why*; older repos
   keep them in `docs/adr/`), other `docs/` design notes, and any mdBook (`book.toml` →
   `docs/SUMMARY.md`).
3. **Conventions**: build/test invocation (justfile / Makefile / package
   scripts / feature flags), code style, and any required workflow — e.g. how to
   add a module/peripheral/kernel, codegen steps, or cross-substrate ABI-sync
   procedures.

## How to apply
- Match the closest existing component; mirror its structure rather than
  introducing a new pattern.
- Follow any required workflow *exactly* (a `just` target, a codegen step, a
  struct-sync procedure, a golden-fixture generator).
- In your final report, **cite which scaffolding docs and decisions you relied on**, so
  the caller can confirm the change landed in-idiom.
