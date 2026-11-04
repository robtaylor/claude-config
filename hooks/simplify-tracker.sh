#!/usr/bin/env bash
# simplify-tracker.sh — enforce global CLAUDE.md's "always run /simplify
# before committing" rule.
#
# Reads the Claude Code hook event JSON from stdin. Tracks per-project
# state in ~/.claude/state/simplify-tracker.json keyed by git toplevel:
#
#   { "<project>": {"simplify_ran_at": "<iso-timestamp>"} }
#
# Presence of simplify_ran_at means: simplify has run since the last commit.
# A successful commit deletes the key, forcing the next commit to wait for
# a fresh simplify. No timestamp comparison required — sidesteps the
# same-wall-clock-second race that bites if simplify and the commit fire
# inside the same second.
#
# Modes:
#   pre-bash    Gate `git commit`; emit `permissionDecision: deny` if
#               simplify hasn't run since the last commit. No-op for any
#               other Bash command.
#   post-bash   Delete simplify_ran_at after a successful `git commit`,
#               forcing the next commit to re-run simplify.
#   pre-skill   Set simplify_ran_at when the Skill tool invokes "simplify".
#
# Bypass: prefix the commit with `CLAUDE_SKIP_SIMPLIFY=1` for mechanical
# commits (rebase fixup, typo fix, an explicit re-commit after a hook
# false-positive). Use sparingly — that prefix is logged in your
# transcript, so it's auditable.

set -euo pipefail

STATE_DIR="$HOME/.claude/state"
STATE_FILE="$STATE_DIR/simplify-tracker.json"
mkdir -p "$STATE_DIR"
[[ -f "$STATE_FILE" ]] || echo '{}' > "$STATE_FILE"

MODE="${1:?usage: $0 <pre-bash|post-bash|pre-skill>}"
INPUT=$(cat)

# Audit log — every invocation appends one line; lets us confirm whether
# the harness is dispatching this hook at all.
echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) mode=$MODE $(echo "$INPUT" | jq -c '{cwd,tool_input}' 2>/dev/null)" \
  >> "$STATE_DIR/simplify-tracker.log" 2>/dev/null || true

CWD=$(echo "$INPUT" | jq -r '.cwd // empty')
PROJECT=$(cd "$CWD" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null || true)
# Not a git project (or no cwd in event) → no enforcement.
[[ -n "$PROJECT" ]] || exit 0

now_iso() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# Set or replace a single key under .<project>. Uses a temp file to keep
# the update atomic relative to readers; concurrent writers may still
# race, but in a single-user workflow that's fine.
set_state_key() {
  local p="$1" k="$2" v="$3"
  jq --arg p "$p" --arg k "$k" --arg v "$v" \
    '.[$p] = ((.[$p] // {}) + {($k): $v})' \
    "$STATE_FILE" > "$STATE_FILE.tmp"
  mv "$STATE_FILE.tmp" "$STATE_FILE"
}

unset_state_key() {
  local p="$1" k="$2"
  jq --arg p "$p" --arg k "$k" 'del(.[$p][$k])' \
    "$STATE_FILE" > "$STATE_FILE.tmp"
  mv "$STATE_FILE.tmp" "$STATE_FILE"
}

case "$MODE" in
  pre-skill)
    SKILL=$(echo "$INPUT" | jq -r '.tool_input.skill // empty')
    if [[ "$SKILL" == "simplify" ]]; then
      set_state_key "$PROJECT" "simplify_ran_at" "$(now_iso)"
    fi
    ;;

  pre-bash)
    CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
    # Match `git commit` (with any flags after) but NOT `git commit-tree`,
    # `commit-msg`, etc. The boundary after `commit` must be EOL or space.
    if ! echo "$CMD" | grep -qE '\bgit[[:space:]]+commit($|[[:space:]])'; then
      exit 0
    fi
    # Explicit opt-out for mechanical commits.
    if echo "$CMD" | grep -q 'CLAUDE_SKIP_SIMPLIFY=1'; then
      exit 0
    fi

    RAN=$(jq -r --arg p "$PROJECT" '.[$p].simplify_ran_at // empty' "$STATE_FILE")
    if [[ -z "$RAN" ]]; then
      jq -n --arg p "$PROJECT" '
        {
          permissionDecision: "deny",
          reason: "/simplify has not been run since the last commit in \($p). Per global CLAUDE.md (\"Always run /simplify before committing\"), invoke /simplify first, then retry the commit. To bypass for a mechanical commit, prefix the command with CLAUDE_SKIP_SIMPLIFY=1."
        }'
    fi
    ;;

  post-bash)
    CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
    if echo "$CMD" | grep -qE '\bgit[[:space:]]+commit($|[[:space:]])'; then
      unset_state_key "$PROJECT" "simplify_ran_at"
    fi
    ;;

  *)
    echo "simplify-tracker: unknown mode '$MODE'" >&2
    exit 1
    ;;
esac
