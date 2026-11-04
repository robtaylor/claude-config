#!/bin/bash
# SessionStart hook: surface acute PRs from the latest digest.
#
# Reads ~/.claude/state/pr-digest.json (populated by ~/.claude/bin/pr-digest,
# scheduled by ~/Library/LaunchAgents/com.claude.pr-digest.plist).
#
# Silent when nothing acute. Emits brief stdout (becomes Claude's session
# context) when there are PRs needing attention or when the digest has gone
# stale itself.

set -u
DIGEST="$HOME/.claude/state/pr-digest.json"
JQ=/opt/homebrew/bin/jq

[ -f "$DIGEST" ] || exit 0
[ -x "$JQ" ] || exit 0

# Bail silently on parse errors — this hook must never block session start.
GENERATED=$("$JQ" -r '.generated_at' "$DIGEST" 2>/dev/null) || exit 0
[ -n "$GENERATED" ] || exit 0

# Digest age in days (POSIX-portable: epoch diff / 86400).
DIGEST_EPOCH=$(date -j -f "%Y-%m-%dT%H:%M:%S" "${GENERATED%%.*}" +%s 2>/dev/null) || exit 0
NOW_EPOCH=$(date +%s)
DIGEST_AGE_DAYS=$(( (NOW_EPOCH - DIGEST_EPOCH) / 86400 ))

ACUTE_COUNT=$("$JQ" '.acute | length' "$DIGEST" 2>/dev/null)
CHRONIC_COUNT=$("$JQ" '.chronic | length' "$DIGEST" 2>/dev/null)
BROKEN_COUNT=$("$JQ" '.broken_main // [] | length' "$DIGEST" 2>/dev/null)
PENDING_COUNT=$("$JQ" '.pending_main // [] | length' "$DIGEST" 2>/dev/null)

# Surface only if there's something acute to act on, broken default-branch CI,
# or the digest itself is stale (>1d at the 6h cadence). Chronic backlog is
# informational, mentioned only alongside something else.
ACTIONABLE=$(( ACUTE_COUNT + BROKEN_COUNT + PENDING_COUNT ))
if [ "$ACTIONABLE" = "0" ] && [ "$DIGEST_AGE_DAYS" -le 1 ]; then
    exit 0
fi

echo "gh-watch banner — digest from ${DIGEST_AGE_DAYS}d ago (~/.claude/state/pr-digest.md for full)"

if [ "$BROKEN_COUNT" -gt 0 ]; then
    echo ""
    echo "Default-branch CI broken (${BROKEN_COUNT}):"
    "$JQ" -r '.broken_main[] | "  · \(.repo) on \(.default_branch) — \(.workflow // "workflow") — \(.info) — \(.url)"' "$DIGEST"
fi

if [ "$PENDING_COUNT" -gt 0 ]; then
    echo ""
    echo "Default-branch CI stuck (${PENDING_COUNT}):"
    "$JQ" -r '.pending_main[] | "  · \(.repo) on \(.default_branch) — pending \(.info) — \(.url)"' "$DIGEST"
fi

if [ "$ACUTE_COUNT" -gt 0 ]; then
    echo ""
    echo "Acute PRs (${ACUTE_COUNT}):"
    "$JQ" -r '.acute[] | "  · \(.repo)#\(.url | split("/") | last) — \(.title) — \(.reasons | join(", ")) — \(.days_since_update)d"' "$DIGEST"
fi

if [ "$CHRONIC_COUNT" -gt 0 ] && [ "$ACTIONABLE" -gt 0 ]; then
    echo ""
    echo "Chronic PR backlog: ${CHRONIC_COUNT} PRs >90d quiet. Not surfaced; review in pr-digest.md if you want to close them out."
fi

if [ "$DIGEST_AGE_DAYS" -gt 1 ]; then
    echo ""
    echo "Digest is ${DIGEST_AGE_DAYS}d old — refresh with: ~/.claude/bin/pr-digest"
fi

exit 0
