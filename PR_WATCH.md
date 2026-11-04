# gh-watch system

Passive monitoring of (a) upstream PRs you've forgotten about and
(b) CI on the default branch of any repo you've pushed to recently.
Refreshes every 6 hours in the background and surfaces only items
needing your attention at session start.

## What it does

- **Every 6 hours** (and once on launch), `~/.claude/bin/pr-digest` runs:
  - `gh search prs --author @me --state open` → walks each PR for
    review/CI/comment state
  - `gh search commits --author @me --committer-date >=<30d ago>` →
    finds active repos, then `gh run list --branch <default>` per repo
    to check default-branch CI

  Output: `~/.claude/state/pr-digest.{json,md}`.

- **Every Claude Code session start**, two hooks fire:
  - `~/.claude/hooks/pr-watch-banner.sh` reads the digest and surfaces
    acute PRs + broken/stuck default-branch CI from any of your active
    repos. Silent when nothing actionable.
  - `~/.claude/hooks/ci-current-repo.sh` fires when the session is in
    a git repo with GitHub Actions, checks the current repo's
    default-branch CI directly (fresh, not from cached digest), and
    surfaces only on red/stuck. Tighter loop than the 6-hourly digest.

- **After every successful `git push`**, Claude follows
  `~/.claude/rules/post-push-ci-check.md` and watches CI in the
  background, reporting on failure.

## Severity tiers (PRs)

Each open PR lands in one of three buckets per `pr-digest`:

| Severity   | Meaning                                                                                                | Surfaced at session start?  |
| ---------- | ------------------------------------------------------------------------------------------------------ | --------------------------- |
| `acute`    | Recent activity (≤60 d) AND a fresh signal: changes requested, maintainer comment, CI red >24 h.      | Yes — listed by name        |
| `healthy`  | Recent activity, nothing pending. Normal in-flight PR.                                                | No                          |
| `chronic`  | Stale >90 d with no fresh acute signal. Backlog you've moved on from.                                 | Counted, not listed         |

The split exists because a `--author=@me --state=open` query against years
of GitHub activity dredges up dozens of long-dead PRs. The chronic tier
acknowledges them ("you have 126 PRs you probably forgot about; review the
markdown digest if you want to close them out") without spamming the
session-start banner.

## Severity tiers (default-branch CI)

For every repo where you've committed in the last 30 days, the digest
fetches the latest CI run on the default branch and classifies it:

| Severity        | Meaning                                                                       | Surfaced at session start?  |
| --------------- | ----------------------------------------------------------------------------- | --------------------------- |
| `broken_main`   | Latest run on default branch failed/cancelled/timed_out.                     | Yes — listed by name + URL  |
| `pending_main`  | Latest run is in progress and >2 h old (probably stuck).                     | Yes — listed                |
| (green/no_runs) | Latest run succeeded, or repo has no Actions configured.                     | No                          |

## Files

| Path                                                  | Purpose                                                     |
| ----------------------------------------------------- | ----------------------------------------------------------- |
| `~/.claude/bin/pr-digest`                             | The data-gathering script (uv-run Python). Walks PRs + active-repo CI. |
| `~/Library/LaunchAgents/com.claude.pr-digest.plist`   | macOS launchd job, fires every 6 hours.                    |
| `~/.claude/hooks/pr-watch-banner.sh`                  | SessionStart hook — reads digest, surfaces acute PRs + broken_main CI. |
| `~/.claude/hooks/ci-current-repo.sh`                  | SessionStart hook — checks current repo's default-branch CI fresh. |
| `~/.claude/rules/post-push-ci-check.md`               | Claude behaviour rule — watches CI after `git push`.       |
| `~/.claude/state/pr-digest.json`                      | Machine-readable digest. Read by the hook.                 |
| `~/.claude/state/pr-digest.md`                        | Human-readable digest. Read by you.                        |
| `~/.claude/state/pr-digest.log`                       | launchd's stdout/stderr capture.                           |

## Manual operations

```bash
# Refresh the digest right now (~30s for ~150 PRs).
~/.claude/bin/pr-digest

# Read the human digest.
cat ~/.claude/state/pr-digest.md

# Inspect launchd state.
launchctl list | grep pr-digest
launchctl print gui/$(id -u)/com.claude.pr-digest

# Reload after editing the plist.
launchctl bootout gui/$(id -u)/com.claude.pr-digest
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.claude.pr-digest.plist

# Test the SessionStart hook output without starting a session.
bash ~/.claude/hooks/pr-watch-banner.sh
```

## Tuning

Thresholds at the top of `~/.claude/bin/pr-digest`:

- `ACUTE_FRESH_DAYS = 60` — acute PR reasons only count if PR is this fresh.
- `CHRONIC_STALE_DAYS = 90` — beyond this with no acute signal → chronic.
- `CI_RED_HOURS = 24` — PR's CI must be red this long to count.
- `RECENT_COMMIT_DAYS = 30` — only check default-branch CI on repos with commits-by-me this fresh.
- `PENDING_RUN_HOURS = 2` — in-progress runs older than this count as stuck.

Bot logins to ignore in the "maintainer awaiting reply" check live in
`BOT_LOGINS` (and any login ending in `[bot]` is auto-skipped).

## Trade-offs

The design choices are recorded in
[`~/.claude/adr/0001-pr-watch-system.md`](adr/0001-pr-watch-system.md).
Tl;dr: launchd over Claude scheduled remote agent, `gh search prs` over
filesystem walking, severity tiers over a flat threshold, bash hook over
Node/TypeScript.
