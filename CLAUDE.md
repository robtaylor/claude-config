# Global Development Guidelines

## General behaviour
- **Push back when I'm wrong**: Don't reflexively agree. If you believe a request is incorrect, say so and demonstrate why. Never say "You're absolutely right".
- **Verify, don't assume**: Don't claim an issue is solved without testing. Confirm conclusions before asserting them.
- **Commit often**: Commit after each cohesive change and push regularly. Always run /simplify before committing unless simplify has already been run for this change.
- **Stop and ask** when: a doc the user referenced can't be found, or a path is getting too complicated.
- **Scripts**: Don't make scripts executable — run via package manager (`uv run`, `pdm run`, `npm run`). Exception: bash or scripts with a proper shebang (e.g. `#!/usr/bin/env -S uv run --script`).
- **Infrastructure**: Make setup/config scripts idempotent where possible.
- **Builds**: Tee output to a file, then head/tail as needed (not head/tail alone).
- **Temp files**: Use `/tmp/claude/`.
- **Assertions**: Add assertions for your assumptions.
- **Actively address fragility**: Address any areas of code fragility raised by simplify or code review.
- **Read repo scaffolding first**: Before implementing in a repo, read its `CLAUDE.md`/`AGENTS.md`/`docs/` (especially `docs/architecture/` and its decision records, or `docs/adr/` in older repos) and follow its conventions. Applies to me AND to any agent I spawn — a subagent does NOT auto-load the `CLAUDE.md` of a repo that isn't the session root, so when delegating work in a sibling/vendored/cloned repo, ensure the agent reads that repo's scaffolding explicitly. See `~/.claude/rules/repo-scaffolding-check.md`.
- **NEVER** delete a .env

## Plan Mode
When the plan file has content from a previous plan:
1. Read existing content first
2. Back it up with a timestamp suffix (e.g., `plan-name.backup-20260411-1430.md`)
3. In the new plan, include a "Previous Plan (incomplete)" section summarizing unfinished items
4. Incorporate relevant incomplete steps where appropriate
5. Produce plans concisely — ask clarifying questions upfront rather than exploring the codebase repeatedly.

## Code Style
- **TypeScript**: ES2022, Node16 modules, strict mode, camelCase
- **Python**: PEP-8, 3.10+, ruff for lint, pyright for types, snake_case
- **Errors**: Custom types with descriptive messages
- **Whitespace**: No trailing whitespace; no whitespace on blank lines
- **File size**: Keep source files under ~20,000 tokens (~70KB = `file_size_bytes / 3.5`). Split larger files into modules.

## Prose Style
When writing prose for project documents, follow `~/.claude/PROSE_STYLE.md`.

# Python

## General
- Prefer `pathlib` over `os.path`
- Use `logging`, not `print`, for debug/trace
- Run `lint`/`test` commands from `pyproject.toml` before committing
- When testing a library, use public APIs (CLI counts as public API)

## Dependency management
- **Default to `uv`**. Detect manager from `pyproject.toml` (look for pdm/poetry/uv keys); if none, use uv.
- **Never** use pip, pip-tools, poetry, or conda directly when uv manages the project.
- **Never** `uv pip install` in a pyproject.toml-managed project.
- For `requirements.txt` projects, use uv to install.
- PDM projects: `pdm install`, `pdm run python ...`, `pdm run pytest ...`.

## uv commands
- Install: `uv add <pkg>` / Remove: `uv remove <pkg>` / Sync: `uv sync`
- Run: `uv run <script>` / `uv run pytest` / `uv run python`
- Prefer [uv workspaces](https://docs.astral.sh/uv/concepts/projects/workspaces/); populate with `pyproject.toml` or PEP 723 inline metadata
- Compiled workspace members: `uv sync -vvv` for build logs
- Fix broken venv: `uv sync --reinstall --dev`
- Workspace deps without project components: `--no-install-workspace`

## Dependency groups (PEP 735)
- Use `[dependency-groups]`, NOT `[project.optional-dependencies]`
- `uv sync --dev` / `uv sync --group <name>`
- Do NOT use `--all-extras` (that's for optional-dependencies)

## PEP 723 inline scripts
- Run: `uv run script.py`
- Modify deps: `uv add/remove <pkg> --script script.py`

## Docker with uv
- Follow https://docs.astral.sh/uv/guides/integration/docker/
- For specific Python versions, install via uv and mount the cache

# Git

- **Always rebase**, never merge branches
- If CI isn't running for a PR, check for base-branch conflicts and rebase if needed
- **Never** use `git add .` or `git add -A`. Add specific files only. Never commit build artifacts or generated PDFs.
- Before suggesting a CI fix, check the actual workflow files — don't assume.
- **Vendored submodules needing patches**: fork upstream, keep a `<project>-integration` branch carrying every in-flight fix, point the submodule at it. Full procedure in `~/.claude/FORKED_DEPS_WORKFLOW.md`.

## Commit attribution (MANDATORY)

Every commit you create MUST include a `Co-developed-by` trailer:
```
Co-developed-by: Claude Code v<version> (<model-id>)
```

Get the version from `claude --version`. Example:
```
Co-developed-by: Claude Code v2.0.76 (claude-opus-4-6)
```

**NEVER**:
- Add `Signed-off-by` for yourself — that's a legal certification reserved for humans
- Include promotional text like "🤖 Generated with Claude Code"
- Include email addresses in the `Co-developed-by` tag

## Refactoring PR commit history
- **Squash bug fixes** into the feature they fix (thread-safety, init bugs, etc.)
- **Keep maintainer feedback** as separate followup commits
- **Preserve valuable test commits**; drop placeholder/documentation-only ones
- Process: `git log --oneline origin/main..HEAD` → `git rebase -i origin/main` → `git push --force-with-lease`
- **Renaming across the codebase**: audit ALL locations first (dirs, includes, docs, build scripts, CI configs). Never partial renames.

## GitHub
- Use `gh` for all GitHub operations
- PR checks: `gh pr check` / `gh pr check --watch`
- Prefer `gh run watch` over polling `gh run list`/`view` (rate limits)
- Use `gh run rerun` instead of empty commits
- Use `actionlint` (via brew) for workflow YAML
- Custom zsh command `gh-look` watches the latest action run
- Always rebase-merge PRs
- Open upstream PRs *and* default-branch CI for every repo you've pushed to recently are tracked passively by `~/.claude/PR_WATCH.md` (launchd-driven digest every 6h + two SessionStart banners). Acute items appear at session start; full list in `~/.claude/state/pr-digest.md`.
- After a successful `git push` to a repo with GitHub Actions, follow `~/.claude/rules/post-push-ci-check.md` — watch CI in background, report only on failure.

# Project docs

Projects follow the docs discipline in <https://github.com/robtaylor/claude-project-discipline> (local copy `~/Code/claude-project-discipline`): area docs in `docs/architecture/`, immutable decision records in `docs/architecture/decisions/`, plans in `docs/plans/`, one handoff per thread in `docs/handoffs/`. To adopt it in a repo, or migrate one from `docs/adr/`, follow that repo's `src/adopting.md` and use `docs/scripts/doctool.py`. A repo's own `CLAUDE.md` takes precedence.

# ~/.claude conventions

- `~/.claude/` uses the same discipline. Decisions about hooks, scripts, agents and conventions go in `~/.claude/docs/architecture/decisions/` (`uv run docs/scripts/doctool.py new decision "<title>"`, then `lint`); the architecture map is `~/.claude/docs/architecture/README.md`.
- Long-form topic guides (debugging, profiling, workflows) live at the top level: `~/.claude/C_CPP_DEBUGGING.md`, `~/.claude/GPU_PROFILING.md`, `~/.claude/FORKED_DEPS_WORKFLOW.md`, `~/.claude/PR_WATCH.md`.

# C/C++

- Use ccache/sccache for large builds; cache ccache state in CI
- For detailed debugging guidance (Rosetta/GDB workarounds, CMake issues, linker order), see `~/.claude/C_CPP_DEBUGGING.md`

# Metal GPU Profiling (macOS / Apple Silicon)
See `~/.claude/GPU_PROFILING.md`.

# Performance Optimization
Validate each optimization with benchmarks before moving on. If no improvement, revert cleanly before the next attempt.
