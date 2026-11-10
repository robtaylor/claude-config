# Decision 0001 — PR-watch system

**Status:** Accepted (2026-05-05). Scope expanded 2026-05-06 — added a
default-branch CI tier (`broken_main`/`pending_main`) to the digest, a
companion current-repo SessionStart hook (`ci-current-repo.sh`) for
fast in-session feedback, and a Claude rule (`post-push-ci-check.md`)
for automatic post-push CI watching. Schedule tightened from every 2
days to every 6 hours since CI failures are time-sensitive.

**Current architecture:** [PR watch](../../../PR_WATCH.md).

## Context

I open PRs upstream as a normal part of working on vendored deps and
side-contributions, then forget to check on them. Maintainer feedback
sits unanswered for weeks, CI silently goes red, PRs go stale. The
specific trigger: discovering 172 open PRs across GitHub when probing
for an integration-branch workflow (see
[`FORKED_DEPS_WORKFLOW.md`](../../../FORKED_DEPS_WORKFLOW.md)) — far more than
I'd estimated, with real maintainer comments awaiting replies on
repos I genuinely still care about.

A passive nudge mechanism would help. Constraints worth naming:

- Should not require me to remember to run anything.
- Should be silent when nothing genuinely needs me.
- Must distinguish "I have a backlog of dead PRs" (chronic, ignore)
  from "this maintainer is waiting on me right now" (acute, surface).
- No per-project setup — must work across every fork I have on
  GitHub without a maintained list.

## Decision

A two-layer system installed in `~/.claude/`:

1. **Data layer** — `~/.claude/bin/pr-digest`, a uv-managed Python
   script that:
   - Calls `gh search prs --author @me --state open --limit 500` once
     to find every PR I have open across GitHub.
   - Walks each PR with `gh pr view --json reviewDecision,
     statusCheckRollup,latestReviews,comments,commits` for detail.
   - Classifies each into one of three severities: `acute`, `healthy`,
     `chronic` (see `PR_WATCH.md` for the matrix).
   - Writes `~/.claude/state/pr-digest.{json,md}`.

2. **Surfacing layer** — `~/.claude/hooks/pr-watch-banner.sh`,
   registered as a `SessionStart` hook in `~/.claude/settings.json`.
   Reads the JSON, emits a brief stdout banner naming each acute PR
   and counting chronic ones; silent when nothing acute.

3. **Schedule** — `~/Library/LaunchAgents/com.claude.pr-digest.plist`
   runs the data-layer script every 6 hours via launchd, with
   `RunAtLoad=true` so the digest is populated immediately on first
   load and every reboot.

### Scope expansion 2026-05-06 — default-branch CI watching

The same PR-watch problem ("what's broken right now that I've forgotten
about") applies to CI on the default branch of repos I push to. The
digest now also walks `gh search commits --author @me --committer-date
>=<30d ago>` to find every repo I've committed to recently, fetches
the latest CI run on each repo's default branch, and classifies into
`broken_main` (failed/cancelled/timed_out) and `pending_main` (in
progress >2h). Both tiers surface in the same SessionStart banner
alongside acute PRs.

A second hook, `~/.claude/hooks/ci-current-repo.sh`, fires at session
start in any git repo and surfaces just the current project's CI on
its default branch — tighter feedback than waiting for the next
6-hourly digest sweep.

For the post-push case (just pushed, want to know if CI passed)
there's now a Claude rule at `~/.claude/rules/post-push-ci-check.md`.
The rule says: after a successful `git push` to a repo with GitHub
Actions configured, kick off `gh run watch --exit-status` in the
background and report the outcome. The user wanted this as a Claude
behaviour rather than a `gpm`-style shell wrapper, so the trigger
lives in rules-loaded-into-context rather than as a binary on PATH.

## Consequences

### What this buys us

- Zero ongoing effort. The digest refreshes itself; the banner appears
  only when there's a reason.
- Cross-project / cross-fork by construction. No "remember to add
  repo X to the watch list" — `gh search prs --author @me` covers
  every PR on GitHub.
- Cheap to run. ~30 seconds and ~150 GitHub API calls every 2 days,
  well inside `gh`'s 5000 req/h budget. No Claude API costs for the
  polling itself.
- Filters out the year-old backlog. The chronic tier converts what
  would be 171 noisy hits into a single "126 PRs >90d quiet" line.

### What it costs us

- macOS-only. launchd is the scheduler; on Linux this would need
  systemd-user or cron. Acceptable: my workstations are all Macs.
- Only fires while the laptop is awake/logged-in. Won't catch up on
  events that happen mid-flight; will simply run on next wake. For
  the "I forget to check at my desk" use case this is plenty.
- Heuristic acute classification. The "maintainer awaiting reply"
  signal can false-positive on bot comments (filtered against a small
  hand-maintained list + `[bot]` suffix) and on irrelevant random
  commenters. Acceptable noise level for v1.
- The chronic tier will quietly accumulate forever unless I
  periodically open the markdown digest and close out abandoned
  PRs. The system doesn't push me to do that — it just stops
  surfacing them.

### Walk-back triggers

- **Need cross-machine awareness** (alerts while travelling, even
  when the Mac is off): swap the launchd schedule for a Claude
  scheduled remote agent (the `schedule` skill, ~15 routine runs/month
  at API cost). Same script, different trigger.
- **Acute classification produces too many false positives**: tighten
  by parsing comment bodies (lightweight LLM pass at digest-generation
  time, not session-start time).
- **>1000 open PRs** (gh search cap): batch the search by year or by
  starred-repos-only.

### Walk-forward extensions, not done in v1

- Daily Slack/email digest of acute items (out of scope — session-start
  banner is the only channel for now).
- Auto-close PRs marked chronic for >365 days (too destructive to
  automate).
- Diff against previous digest to surface "newly turned acute" items
  specifically (would need state in `~/.claude/state/pr-digest.json`
  to support — not hard, just deferred).

## Why these picks specifically

### launchd over Claude scheduled remote agent

The polling job is pure data gathering — no language-model reasoning
needed. Paying API cost (~15 routine runs/month) for what's a
30-second `gh` loop is wasteful when launchd does it for free. The
scheduled-agent skill is the right tool when a job needs Claude to
*think* on a schedule (triage, summarisation with judgement); not for
shelling out to `gh`.

### `gh search prs --author @me` over per-project lists

A maintained list of "watch this repo" entries is the kind of thing
that goes stale (you forget to add new forks; you keep entries for
repos you've abandoned). The GitHub-side search is the source of
truth — every PR I've authored that's still open, by definition.

### Severity tiers (acute/healthy/chronic) over a flat threshold

A single "needs action" threshold either dredges up year-old PRs
(if loose) or misses real maintainer comments (if tight). Three
tiers let the SessionStart hook be loud about acute items, silent
about healthy ones, and *count* chronic ones so I can choose to
review the backlog without being nagged about it constantly.

### Bash for the SessionStart hook, Python for the data layer

The hook does one thing — read JSON, emit a few lines. Bash + jq
is the natural fit and matches the convention of other hooks in
`~/.claude/hooks/` that are simple readers (`persist-project-dir.sh`).
The data layer has actual classification logic (filters, sort
keys, severity decisions) — Python keeps that readable. Both
choices match the pattern already in `~/.claude/settings.json`
where bash, Node, and `uv run` hooks coexist.

### Surface only acute, count chronic

Surfacing all 14 acute items by name at session start gives me
something to act on. Surfacing 126 chronic ones would be noise I'd
quickly learn to ignore — and once I'm ignoring the banner, the
acute items get lost too. Counting chronic preserves the "have I
stopped caring about these" awareness without breaking the
signal-to-noise ratio.

### `gh search commits --author @me` for active-repo discovery (CI tier)

Same logic as the PR query: maintaining a "repos to watch" list goes
stale. Recent committer-date filter (30 days) gives the working set
of "repos I might still care about" without a list. Cap at 200
commits returned ≈ 5–20 unique repos in practice — small enough that
the per-repo CI fetch (1–2 gh calls each) doesn't bloat the digest.

### Two CI surfaces: digest tier (background) + current-repo hook (in-session)

The digest is for the question "which of my projects are red right
now while I'm not in them?" — answered passively at session start
from cached state. The current-repo hook is for "I just `cd`'d into
this project; what's CI doing on the default branch?" — answered
fresh per session. They overlap only when you happen to be in a repo
that's also in the digest's broken_main set, which is exactly when
you'd want both confirming the same thing.

### Post-push as a Claude rule, not a shell wrapper

A `gpm` shell function would work and would be cheaper (no Claude
involvement). But the user prefers the trigger to live in Claude's
context — chains naturally with the existing "after the push, what
next?" conversational flow, doesn't require a new binary on PATH,
and lets Claude apply judgement (skip the watch on tag pushes, batch
sequential pushes, etc.) that a flat shell wrapper couldn't.

## Links

- [`~/.claude/PR_WATCH.md`](../../../PR_WATCH.md) — user-facing description and operational commands.
- [`~/.claude/bin/pr-digest`](../../../bin/pr-digest) — data-layer script (PRs + default-branch CI).
- [`~/.claude/hooks/ci-current-repo.sh`](../../../hooks/ci-current-repo.sh) — current-project CI SessionStart hook.
- [`~/.claude/rules/post-push-ci-check.md`](../../../rules/post-push-ci-check.md) — Claude behaviour rule for post-push CI watching.
- [`~/.claude/hooks/pr-watch-banner.sh`](../../../hooks/pr-watch-banner.sh) — SessionStart hook.
- [`~/Library/LaunchAgents/com.claude.pr-digest.plist`](file:///Users/roberttaylor/Library/LaunchAgents/com.claude.pr-digest.plist) — launchd schedule.
- [`~/.claude/FORKED_DEPS_WORKFLOW.md`](../../../FORKED_DEPS_WORKFLOW.md) — the upstream workflow this complements.
