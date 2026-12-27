# Post-Push CI Check

After a successful `git push`, automatically watch CI for the repo if it
has GitHub Actions configured, and report the result in one line.

## When to fire

- Right after a `git push` that returned exit 0.
- AND the repo has GitHub Actions: `ls .github/workflows/*.yml .github/workflows/*.yaml >/dev/null 2>&1` succeeds.

If those conditions aren't met, do nothing (no CI to watch, or push didn't succeed).

## How to do it

Run one of these through `Bash` with `run_in_background: true`, once per push. The harness notifies you when it exits. Don't write your own polling loop: every session shares one API limit.

**The branch has an open PR:** wait for GitHub's events. Each pass reads the checks first, because earlier events aren't replayed.

```bash
sleep 10; url=$(gh pr view --json url --jq .url)
for _ in $(seq 12); do
  out=$(gh pr checks "$url" 2>&1); rc=$?
  [ $rc -eq 8 ] || break   # 8 = still pending
  gh event listen --resource "$url" --event com.github.pull_request.check_suite.status.changed.v1 --timeout 5m >/dev/null 2>&1
  case $? in 0|8) ;; *) sleep 60 ;; esac   # listener unavailable
done
[ $rc -eq 8 ] && { out=$(gh pr checks "$url" 2>&1); rc=$?; }   # it may have finished during the last wait
echo "$out"; exit $rc
```

**No PR, such as a push to `main`:** events cover only PRs, so watch each run by ID at a slow interval.

```bash
sleep 10; rc=0
for id in $(gh run list --commit "$(git rev-parse HEAD)" --json databaseId --jq '.[].databaseId'); do
  gh run watch "$id" --exit-status --interval 60 >/dev/null 2>&1 || rc=1
  gh run view "$id" --json workflowName,conclusion,url --jq '"\(.conclusion) \(.workflowName) \(.url)"'
done; exit $rc
```

## Reporting

- **Success** (the command exits 0): one short line — "CI green: <workflow>". Don't elaborate.
- **Failure** (the command exits non-zero): name the failed workflow + a link to the run page. Ask whether to investigate; don't try to fix unless asked. If `gh run view --log-failed` would help diagnose, suggest it but don't run it unsolicited.
- **Still pending** (exit 8): say so with the PR link, and don't start another watch.
- **No run found** (no run IDs, or "no checks reported"): silent. The push may not have triggered anything; that's the user's intent and not a problem.

## Skip when

- The user explicitly says not to ("just push, don't watch", "skip CI").
- You're pushing many commits in a sequence (e.g. iterating on a feature branch). Watch only after the *final* push of a logical batch, not each one. A reasonable heuristic: if the push was followed by another `git push` within 2 minutes, drop the older watch.
- The repo has no GitHub Actions config (handled by the detection above).
- Pushing tags only (`git push --tags`), since these usually have separate release workflows that take much longer than a normal CI run.

## Why this rule exists

Pushing to `main`/`master` is high-stakes (no PR gate). The user wants Claude to watch CI automatically rather than maintain a `gpm`-style shell wrapper, so the convention lives here.

The passive PR-watch system (`~/.claude/PR_WATCH.md`) catches CI failures eventually via its 6-hour `broken_main` digest pass. This rule makes the feedback tight (~3 min after push instead of up to 6h).

## Sister system

For passive cross-repo CI checks while not in a session, see [`~/.claude/PR_WATCH.md`](../PR_WATCH.md). Decision history in [Decision 0001](../docs/architecture/decisions/0001-pr-watch-system.md).
