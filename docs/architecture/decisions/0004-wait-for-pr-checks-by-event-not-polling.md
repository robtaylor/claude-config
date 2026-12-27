# Decision 0004 — Wait for PR checks by event, not polling

**Status:** Accepted (2026-12-27).

**Current architecture:** [Post-push CI check](../../../rules/post-push-ci-check.md).

**TL;DR.** In the context of watching CI after a push, facing an API limit shared by every session, we chose GitHub's event listener for PRs and a slow poll elsewhere, accepting a dependency on a preview feature.

## Context

Sessions had been hitting GitHub's limit of 5,000 requests an hour. Transcripts showed 102 uses of `gh run watch` at its default 3-second refresh, and more than 200 hand-written polling loops.

## Decision

1. For a branch with an open PR, the rule waits with `gh event listen` and reads the checks after each event.
2. For other pushes, it uses `gh run watch` with a 60-second interval.
3. Hand-written polling loops around `gh` are out.
4. A passing run is reported in one line. Silence would look the same as a watch that had died.

## Alternatives considered

- **Slower polling everywhere** — rejected because the cost still grows with the number of sessions.
- **Rely on the 6-hourly digest** — rejected because failures on `main` need faster feedback.

## Consequences

- Waiting on a PR costs a few requests instead of a steady stream.
- `gh event listen` is in preview. When it fails, the loop falls back to one check a minute.
- The listener had connected successfully when this was decided, but nobody had yet seen it deliver an event.

## Walk-back options

- **If events turn out unreliable** — use `gh pr checks --watch --interval 60`.
