# Post-Push CI Check

After a successful `git push`, automatically watch CI for the repo if it
has GitHub Actions configured. Surface the outcome to the user — silent
on success, named failure on red.

## When to fire

- Right after a `git push` that returned exit 0.
- AND the repo has GitHub Actions: `ls .github/workflows/*.yml .github/workflows/*.yaml >/dev/null 2>&1` succeeds.

If those conditions aren't met, do nothing (no CI to watch, or push didn't succeed).

## How to do it

Sleep a few seconds to let GitHub register the new workflow run, then watch it in the background:

```bash
(sleep 10 && gh run watch --exit-status >/tmp/claude/gh-run-watch-$$.log 2>&1) &
```

Better: kick off `gh run watch --exit-status` via `Bash` with `run_in_background: true`. The harness will notify you when it completes; report the result then. Don't poll, sleep, or block.

## Reporting

- **Success** (`gh run watch` exits 0): one short line — "CI green: <workflow>". Don't elaborate.
- **Failure** (`gh run watch` exits non-zero): name the failed workflow + a link to the run page. Ask whether to investigate; don't try to fix unless asked. If `gh run view --log-failed` would help diagnose, suggest it but don't run it unsolicited.
- **No run found** (gh exits with "no in-progress runs"): silent. The push may not have triggered anything; that's the user's intent and not a problem.

## Skip when

- The user explicitly says not to ("just push, don't watch", "skip CI").
- You're pushing many commits in a sequence (e.g. iterating on a feature branch). Watch only after the *final* push of a logical batch, not each one. A reasonable heuristic: if the push was followed by another `git push` within 2 minutes, drop the older watch.
- The repo has no GitHub Actions config (handled by the detection above).
- Pushing tags only (`git push --tags`), since these usually have separate release workflows that take much longer than a normal CI run.

## Why this rule exists

Pushing to `main`/`master` is high-stakes (no PR gate). The user wants Claude to watch CI automatically rather than maintain a `gpm`-style shell wrapper, so the convention lives here.

The passive PR-watch system (`~/.claude/PR_WATCH.md`) catches CI failures eventually via its 6-hour `broken_main` digest pass. This rule makes the feedback tight (~3 min after push instead of up to 6h).

## Sister system

For passive cross-repo CI checks while not in a session, see [`~/.claude/PR_WATCH.md`](../PR_WATCH.md). Decision history in [`~/.claude/adr/0001-pr-watch-system.md`](../adr/0001-pr-watch-system.md).
