---
name: build
description: Workflow orchestrator that chains existing skills for feature development
user_invocable: true
keywords: [build, greenfield, brownfield, tdd, refactor, workflow, orchestrate]
---

# Build - Workflow Orchestrator

Take a feature from idea to committed code by running the phases below in order, passing each phase's output to the next and stopping for the user at the checkpoints.

```
/build <mode> [options] [description]
/build resume thoughts/shared/handoffs/<session>/
```

## Choosing the mode

Take the mode, options and description from the arguments. If any are missing, work out what you can from the request and the repo, and ask only for what is left, in one AskUserQuestion call. Before starting, show the mode, the phases, the options and the description, and ask whether to proceed.

| Mode | Phases | Use for |
|------|--------|---------|
| `greenfield` | discovery, plan, validate, implement, commit, PR | New feature from scratch |
| `brownfield` | onboard, research, plan, validate, implement | Feature in an existing codebase |
| `tdd` | plan, implement test-first | Test-first implementation |
| `refactor` | impact, plan, implement test-first | Restructuring without changing behavior |

| Option | Effect |
|--------|--------|
| `--skip-discovery` | Use the existing spec or description |
| `--skip-validate` | Skip plan validation |
| `--skip-commit` | Leave changes uncommitted |
| `--skip-pr` | Don't open a PR |
| `--parallel` | Run onboard and research at the same time |
| `--no-checkpoint` | Skip the checkpoints below |

## Phases

| Phase | How | Output |
|-------|-----|--------|
| discovery | `discovery-interview` skill, in this conversation, because it needs the user's answers | `thoughts/shared/specs/` |
| onboard | `onboard` agent | `thoughts/ledgers/` |
| research | `research-codebase` agent, asked how the feature should fit the existing code | `thoughts/shared/research/` |
| impact | `tldr impact <target> src/ --depth 3` and `tldr arch src/` | the session directory |
| plan | `plan-agent` agent, given the paths of the ledger, spec, research and impact results that exist | `thoughts/shared/plans/` |
| validate | `validate-agent` agent, given the plan path | the session directory |
| implement | Work directly for a small plan. For a large one, give each task to a `kraken` agent with the plan path, its task and the previous task's result | code and tests |
| commit | `commit` skill | commits |
| PR | `gh pr create`, or `gh pr edit` if a PR exists, with a description drawn from the changes | the PR |

These output paths are defaults. If the project's `CLAUDE.md` gives its own location for any of them, use that, and tell each agent in its prompt to write there.

## Checkpoints

Stop and wait for the user:
- after discovery, to confirm the spec
- after impact analysis, to review it before planning
- after the plan, to approve it, change it or stop
- after validation, if it found issues
- after each implementation phase, with test results and anything that needs manual checking
- before committing, to approve the files and message

## Session state

Keep state in `thoughts/shared/handoffs/build-<YYYYMMDD>-<description>/orchestration.yaml`: mode, options, description, and each phase with its status (`pending`, `complete`, `blocked`), output path and any blocker. Update it as each phase ends. `resume` reads it and continues from the first phase that is not complete.

If a phase fails or is blocked, record why, then tell the user what happened and offer to retry, fix the cause, skip the phase or stop.
