#!/bin/bash
# SessionStart hook: surface CI failures on the current repo's default branch.
#
# Runs only when the session starts inside a git repo. Cheap (one or two gh
# calls). Silent when CI is green or the run is too young to worry about.
#
# Complements ~/.claude/bin/pr-digest's broken_main tier — that runs every
# few hours and covers all your active repos in the background; this one
# fires when you `cd` into a project and gives you the freshest signal.

set -u

# Bail silently on any failure — must never block session start.
exec 2>/dev/null

# CDPATH and similar can cause `cd` weirdness; rely on caller's cwd.
[ -d .git ] || git rev-parse --git-dir >/dev/null || exit 0

GH=/opt/homebrew/bin/gh
JQ=/opt/homebrew/bin/jq
[ -x "$GH" ] && [ -x "$JQ" ] || exit 0

# Skip if no GitHub Actions workflows configured.
ls .github/workflows/*.yml .github/workflows/*.yaml >/dev/null 2>&1 || exit 0

# Default branch for the origin remote.
DEFAULT=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's@^origin/@@')
[ -n "$DEFAULT" ] || DEFAULT=main

RUN_JSON=$("$GH" run list --branch "$DEFAULT" --limit 1 \
    --json status,conclusion,workflowName,createdAt,url 2>/dev/null) || exit 0
[ -n "$RUN_JSON" ] && [ "$RUN_JSON" != "[]" ] || exit 0

STATUS=$(echo "$RUN_JSON" | "$JQ" -r '.[0].status // "" | ascii_downcase')
CONCLUSION=$(echo "$RUN_JSON" | "$JQ" -r '.[0].conclusion // "" | ascii_downcase')
WORKFLOW=$(echo "$RUN_JSON" | "$JQ" -r '.[0].workflowName // "workflow"')
URL=$(echo "$RUN_JSON" | "$JQ" -r '.[0].url')
CREATED=$(echo "$RUN_JSON" | "$JQ" -r '.[0].createdAt')

# Age in seconds.
CREATED_EPOCH=$(date -j -f "%Y-%m-%dT%H:%M:%SZ" "$CREATED" +%s 2>/dev/null) || exit 0
NOW_EPOCH=$(date +%s)
AGE_HOURS=$(( (NOW_EPOCH - CREATED_EPOCH) / 3600 ))

case "$STATUS" in
    completed)
        case "$CONCLUSION" in
            failure|cancelled|timed_out|action_required|startup_failure)
                echo "Current-repo CI: 🔴 ${WORKFLOW} (${CONCLUSION}) on ${DEFAULT} — ${URL}"
                ;;
        esac
        ;;
    in_progress|queued)
        if [ "$AGE_HOURS" -ge 2 ]; then
            echo "Current-repo CI: ⏳ ${WORKFLOW} (in_progress ${AGE_HOURS}h) on ${DEFAULT} — ${URL}"
        fi
        ;;
esac

exit 0
