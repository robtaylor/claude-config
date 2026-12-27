---
name: resume-handoff
description: Resume a thread of work from its handoff in docs/handoffs/, checking the handoff against the repo first
---

# Resume work from a handoff

This skill follows the project docs discipline. You only need `docs/handoff-discipline.md` when resolving the thread.

## Find the handoff

Live handoffs are `docs/handoffs/<topic>-handoff.md`, one per thread of work.

- **Path or topic given:** use the matching file.
- **Nothing given:** if there's only one live handoff, use it. Otherwise list them with their "next session should pick up" line and ask which thread to resume.
- **No match:** say so and list what's there.

## Check it against the repo

Read the whole handoff. It describes the repo at the moment it was written. Before relying on it:

1. Run its verification command and compare the result with what it says to expect.
2. Check that the commits and files it names are there, and look at what has landed since.

Then read the plan, decisions and area docs that the next step depends on. Read them in this session, not through a subagent, because they're the context you'll work from. Open the other links when you need them.

## Report, then start

Tell the user briefly:

- where the thread stands, and anything that no longer matches the handoff
- the follow-ups and critical context that still matter
- the step you'll take next, normally the handoff's "next session should pick up"

If the handoff matches the repo and the next step is clear, start on it. Ask first if they disagree, if verification fails, or if the next step depends on a choice only the user can make.

If you delegate part of the work, pass on the critical context and `file:line` references it needs. A subagent won't have read the handoff.

## When the thread is resolved

Migrate every load-bearing piece to its permanent home using the table under "Resolution" in `docs/handoff-discipline.md`, then `git rm` the handoff in the same commit. Run `uv run docs/scripts/doctool.py lint` before committing.

If work remains at the end of the session, update the same handoff in place. A thread has at most one.
