#!/bin/bash
# pipe-stage-permissions.sh — PreToolUse hook for Claude Code
#
# Fixes prefix-matching limitations in Claude Code's permission system:
#
# 1. Pipes: `foo | tee /tmp/x` doesn't match Bash(tee:*)
# 2. Leading comments: `# comment\njq ...` doesn't match Bash(jq:*)
# 3. Env var prefixes: `CC=gcc make` doesn't match Bash(make:*)
# 4. Project binaries: `build_metal/lu_bench` isn't in global allow list
#
# Additional features:
# - Reads a hand-edited local allowlist (approved-patterns.json, see
#   Decision 0003) for binaries and env var assignments that aren't in the
#   global settings.json.
# - Sensitive env vars (PATH, LD_*, DYLD_*, etc.) are auto-approved if
#   their values are project-local; checked against local allowlist if not.
#
# Design: the command is split into stages on |, ||, &&, &, ; and newlines
# outside quotes, backticks and parentheses, and each stage is checked on its
# own. Heredoc bodies are split too, so they usually get no decision.
# The hook returns "allow" only when every stage matches. Otherwise it
# exits 0 with no decision, so the normal permission flow (prompt or auto
# mode) runs. A stage that contains $(...), backticks, <(...) or >(...) is
# never auto-allowed, because the substituted command is not checked.
# Commands in NEVER_AUTO_ALLOW are never auto-allowed either (Decision 0005).
# To approve commands, prefer this staged approach to a single regex over
# the whole command, which breaks on nesting and quoting.

set -eo pipefail

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
APPROVED_FILE="$HOOK_DIR/approved-patterns.json"

INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
CWD=$(echo "$INPUT" | jq -r '.cwd // empty')

if [ -z "$COMMAND" ]; then
  exit 0  # no command, pass through
fi

# Use cwd from hook input, fall back to PWD
if [ -z "$CWD" ]; then
  CWD="$PWD"
fi

# Strip leading comment lines (# ...) and blank lines. This ignores quotes,
# so only the early exits use the result; the checks read RAW_COMMAND.
RAW_COMMAND="$COMMAND"
STRIPPED="$(echo "$COMMAND" | sed '/^[[:space:]]*#/d; /^[[:space:]]*$/d')"
COMMENTS_STRIPPED=false
if [ "$STRIPPED" != "$COMMAND" ]; then
  COMMENTS_STRIPPED=true
fi
COMMAND="$STRIPPED"

if [ -z "$COMMAND" ]; then
  exit 0  # nothing left after stripping comments
fi

# ── Commands that are never auto-allowed ──────────────────────────────
# The commands that rules/destructive-commands.md says to confirm, and
# wrappers that run whatever they are given. The hook can't tell whether an
# agent is in its own worktree, where the rule allows them, so it leaves that
# to the normal permission flow. The whole text is scanned, quotes included,
# to catch commands passed as arguments. A false match only means that the
# normal flow runs.

START="(^|[[:space:];|&(){}\"'\`/\\\\])"  # what may precede a command name
END="([[:space:];|&(){}\"'\`]|\$)"
ARGS="[[:space:]]([^;|&]*[[:space:]])?"  # any arguments in between
KEYWORD="((do|then|else|elif|if|while|until|!)[[:space:]]+)*"
ASSIGN="([A-Za-z_][A-Za-z0-9_]*=(\"[^\"]*\"|'[^']*'|[^[:space:]]*)[[:space:]]+)*"

NEVER_AUTO_ALLOW=(
  "${START}(rm|rmdir|unlink|trash)${END}"
  "${START}find${ARGS}-(delete|exec|execdir|ok|okdir)${END}"
  "${START}git${ARGS}(checkout|restore|reset|clean|stash|rebase|merge)${END}"
  "${START}git${ARGS}switch${ARGS}(-[a-zA-Z]*[fC][a-zA-Z]*|--force|--force-create|--discard-changes)${END}"
  "${START}git${ARGS}branch${ARGS}(-[a-zA-Z]*[DMCf][a-zA-Z]*|--force)${END}"
  "${START}git${ARGS}worktree${ARGS}remove${ARGS}(-f+|--force)${END}"
  "${START}git${ARGS}push${ARGS}(-[a-zA-Z]*[fd][a-zA-Z]*|--force[^[:space:]]*|--delete|--mirror|--prune|[+:][^[:space:]]+)${END}"
  "(^|[;|&({])[[:space:]]*${KEYWORD}${ASSIGN}(xargs|env|time|timeout|watch|tmux|screen)${END}"
)

# Join continued lines, so arguments stay with their command
JOINED="${RAW_COMMAND//\\$'\n'/ }"
SCAN_ARGS=()
for pattern in "${NEVER_AUTO_ALLOW[@]}"; do SCAN_ARGS+=(-e "$pattern"); done
if grep -Eq "${SCAN_ARGS[@]}" <<< "$JOINED"; then
  exit 0  # no decision: the normal permission flow runs
fi

# ── Load allow lists ──────────────────────────────────────────────────

# 1. Global: settings.json Bash(prefix:*) patterns
SETTINGS="$HOME/.claude/settings.json"
ALLOWED_PREFIXES=()
if [ -f "$SETTINGS" ]; then
  while IFS= read -r line; do
    [ -n "$line" ] && ALLOWED_PREFIXES+=("$line")
  done < <(
    jq -r '.allow[]? // empty' "$SETTINGS" |
    grep '^Bash(' |
    sed -n 's/^Bash(\(.*\))$/\1/p' |
    sed 's/:\*$//' |
    sed 's/ \*$//' |
    sort -u
  )
fi

# 2. Local: approved-patterns.json — binaries and env_vars globs
APPROVED_BINARIES=()
APPROVED_ENV_VARS=()
if [ -f "$APPROVED_FILE" ]; then
  while IFS= read -r line; do
    [ -n "$line" ] && APPROVED_BINARIES+=("$line")
  done < <(jq -r '.binaries[]? // empty' "$APPROVED_FILE" 2>/dev/null)
  while IFS= read -r line; do
    [ -n "$line" ] && APPROVED_ENV_VARS+=("$line")
  done < <(jq -r '.env_vars[]? // empty' "$APPROVED_FILE" 2>/dev/null)
fi

if [ ${#ALLOWED_PREFIXES[@]} -eq 0 ] && [ ${#APPROVED_BINARIES[@]} -eq 0 ]; then
  exit 0  # nothing to match against
fi

# ── Sensitive env var detection ───────────────────────────────────────

SENSITIVE_VAR_PREFIXES=(
  "PATH=" "LD_" "DYLD_" "PYTHONPATH=" "PYTHONHOME="
  "NODE_PATH=" "GEM_PATH=" "GEM_HOME=" "RUBYLIB="
  "PERL5LIB=" "CLASSPATH=" "GOPATH="
)

is_sensitive_var() {
  local assignment="$1"
  for prefix in "${SENSITIVE_VAR_PREFIXES[@]}"; do
    if [[ "$assignment" == "$prefix"* ]]; then
      return 0
    fi
  done
  return 1
}

# ── Path safety checks ───────────────────────────────────────────────

is_project_local() {
  local path="$1"
  if [ -z "$path" ] || [[ "$path" == *'$'* ]]; then
    return 1
  fi
  if [[ "$path" != /* ]]; then
    path="$CWD/$path"
  fi
  if [ -e "$path" ]; then
    path="$(cd "$(dirname "$path")" 2>/dev/null && pwd)/$(basename "$path")"
  else
    while [[ "$path" == *"/.."* ]]; do
      path="$(echo "$path" | sed 's|/[^/][^/]*/\.\./|/|g')"
    done
  fi
  [[ "$path" == "$CWD"/* || "$path" == "$CWD" ]]
}

get_var_value() {
  local assignment="$1"
  local value="${assignment#*=}"
  if [[ "$value" =~ ^\"(.*)\"$ ]]; then
    value="${BASH_REMATCH[1]}"
  elif [[ "$value" =~ ^\'(.*)\'$ ]]; then
    value="${BASH_REMATCH[1]}"
  fi
  echo "$value"
}

# Check if a sensitive env var is safe: project-local OR in local allowlist.
is_safe_sensitive_var() {
  local assignment="$1"
  local value
  value="$(get_var_value "$assignment")"

  # Strip quotes from the value: patterns in approved-patterns.json are
  # written without them
  local var_name="${assignment%%=*}"
  local normalized="${var_name}=${value}"

  # Shell variable references can't be verified
  if [[ "$value" == *'$'* ]]; then
    # Still check the allowlist
    for pattern in "${APPROVED_ENV_VARS[@]}"; do
      # shellcheck disable=SC2254
      if [[ "$normalized" == $pattern ]]; then
        return 0
      fi
    done
    return 1
  fi

  # Check each colon-separated path component
  local IFS=':'
  local components
  read -ra components <<< "$value"
  local all_local=true
  for component in "${components[@]}"; do
    [ -z "$component" ] && continue
    if ! is_project_local "$component"; then
      all_local=false
      break
    fi
  done
  if [ "$all_local" = true ]; then
    return 0
  fi

  # Not project-local — check local allowlist (glob matching)
  for pattern in "${APPROVED_ENV_VARS[@]}"; do
    # shellcheck disable=SC2254
    if [[ "$normalized" == $pattern ]]; then
      return 0
    fi
  done
  return 1
}

# ── Binary matching ──────────────────────────────────────────────────

is_project_binary() {
  local cmd="$1"
  local binary="${cmd%% *}"
  if [[ "$binary" != */* ]]; then
    return 1
  fi
  is_project_local "$binary"
}

# Check binary against local allowlist (glob matching)
is_approved_binary() {
  local cmd="$1"
  local binary="${cmd%% *}"
  for pattern in "${APPROVED_BINARIES[@]}"; do
    # shellcheck disable=SC2254
    if [[ "$binary" == $pattern ]]; then
      return 0
    fi
  done
  return 1
}

# ── Core matching function ───────────────────────────────────────────

trim() {  # result in REPLY, to avoid a subshell
  REPLY="${1#"${1%%[![:space:]]*}"}"
  REPLY="${REPLY%"${REPLY##*[![:space:]]}"}"
}

matches_allowed() {
  local cmd
  trim "$1"; cmd="$REPLY"

  # Strip leading env var assignments
  while [[ "$cmd" =~ ^([A-Za-z_][A-Za-z0-9_]*=) ]]; do
    local assignment="${cmd%%[[:space:]]*}"
    if is_sensitive_var "$assignment"; then
      if ! is_safe_sensitive_var "$assignment"; then
        return 1  # unsafe sensitive var — force prompt
      fi
    fi
    # Strip: VAR="value", VAR='value', or VAR=value
    if [[ "$cmd" =~ ^[A-Za-z_][A-Za-z0-9_]*=\"[^\"]*\"[[:space:]]+(.*) ]]; then
      cmd="${BASH_REMATCH[1]}"
    elif [[ "$cmd" =~ ^[A-Za-z_][A-Za-z0-9_]*=\'[^\']*\'[[:space:]]+(.*) ]]; then
      cmd="${BASH_REMATCH[1]}"
    elif [[ "$cmd" =~ ^[A-Za-z_][A-Za-z0-9_]*=[^[:space:]\"\']*[[:space:]]+(.*) ]]; then
      cmd="${BASH_REMATCH[1]}"
    else
      break
    fi
  done

  # Check global allow list prefixes
  for prefix in "${ALLOWED_PREFIXES[@]}"; do
    if [[ "$cmd" == "$prefix" || "$cmd" == "$prefix"[[:space:]]* ]]; then
      return 0
    fi
  done

  # Check project-local binary
  if is_project_binary "$cmd"; then
    return 0
  fi

  # Check local approved binaries
  if is_approved_binary "$cmd"; then
    return 0
  fi

  return 1
}

# ── Early exit for simple, untransformed commands ────────────────────

has_env_prefix=false
has_project_binary=false
first_line="$(echo "$COMMAND" | head -1 | sed 's/^[[:space:]]*//')"
if [[ "$first_line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
  has_env_prefix=true
fi
first_binary="${first_line%% *}"
if [[ "$first_binary" == */* ]]; then
  if is_project_local "$first_binary" || is_approved_binary "$first_line"; then
    has_project_binary=true
  fi
fi

if [[ "$COMMENTS_STRIPPED" == false && "$has_env_prefix" == false && "$has_project_binary" == false && "$COMMAND" != *"|"* && "$COMMAND" != *"&&"* && "$COMMAND" != *";"* ]]; then
  clean_line="$(echo "$first_line" | sed 's/[0-9]*>&[0-9]*//g' | sed 's/[[:space:]]*$//')"
  if matches_allowed "$clean_line"; then
    exit 0  # simple command, normal permissions handle it
  fi
fi

# ── Quote-aware split into stages ─────────────────────────────────────
# Splits on |, ||, &&, &, ; and newlines — but only outside single/double
# quotes, backticks, and parentheses (subshells/$()). The & in a redirection
# such as 2>&1 or &> doesn't split. This is the only place that drops
# comments and joins continued lines, because a pass that ignores quotes can
# hide a command. If a quote or parenthesis is never closed, the split can't
# be trusted, so an unmatchable stage is added.

STAGE_SEP=$'\x1E'  # ASCII Record Separator
split_output=$(printf '%s\n' "$RAW_COMMAND" | awk -v sep="$STAGE_SEP" -v sq="'" '
{ buf = buf (NR > 1 ? "\n" : "") $0 }
END {
  in_sq = 0; in_dq = 0; paren = 0; bt = 0; stage = ""
  n = length(buf)
  for (i = 1; i <= n; i++) {
    c = substr(buf, i, 1)
    nc = (i < n) ? substr(buf, i+1, 1) : ""
    pc = (i > 1) ? substr(buf, i-1, 1) : "\n"
    if (in_sq)    { stage = stage c; if (c == sq) in_sq = 0; continue }
    if (c == "\\") { stage = stage (nc == "\n" ? " " : c nc); i++; continue }
    if (in_dq)    { stage = stage c; if (c == "\"") in_dq = 0; continue }
    if (bt)       { stage = stage c; if (c == "`") bt = 0; continue }
    if (c == "#" && pc ~ /[ \t\n;|&(]/) {
      while (i < n && substr(buf, i+1, 1) != "\n") i++
      continue
    }
    if (c == sq)  { in_sq = 1; stage = stage c; continue }
    if (c == "\"") { in_dq = 1; stage = stage c; continue }
    if (c == "`") { bt = 1; stage = stage c; continue }
    if (c == "(") { paren++; stage = stage c; continue }
    if (c == ")" && paren > 0) { paren--; stage = stage c; continue }
    if (paren > 0) { stage = stage c; continue }
    if (c ~ /[|;\n]/ || (c == "&" && nc != ">" && pc !~ /[<>]/)) {
      printf "%s%s", stage, sep; stage = ""; continue
    }
    stage = stage c
  }
  printf "%s%s", stage, sep
  if (in_sq || in_dq || bt || paren > 0) printf "<unclosed quote or parenthesis>%s", sep
}')

STAGES=()
while IFS= read -r -d "$STAGE_SEP" seg; do
  [ -n "$seg" ] && STAGES+=("$seg")
done <<< "$split_output"

# ── Check each stage ─────────────────────────────────────────────────

effective_cwd="$CWD"
all_match=true
unmatched_stage=""

for stage in "${STAGES[@]}"; do
  # Strip fd duplications such as 2>&1, and surrounding whitespace
  clean="$stage"
  if [[ "$clean" == *'>&'* ]]; then
    clean="$(sed 's/[0-9]*>&[0-9]*//g' <<< "$clean")"
  fi
  trim "$clean"; clean="$REPLY"
  [ -z "$clean" ] && continue

  # Command and process substitutions run commands this hook never sees,
  # so a stage containing one is never auto-allowed. This comes first, so
  # that none of the shortcuts below can skip it.
  if [[ "$stage" == *'$('* || "$stage" == *'`'* || "$stage" == *'<('* || "$stage" == *'>('* ]]; then
    all_match=false
    unmatched_stage="$clean"
    break
  fi

  # Strip shell keyword prefixes to check the actual command
  if [[ "$clean" =~ ^$KEYWORD ]]; then
    clean="${clean#"${BASH_REMATCH[0]}"}"
  fi

  # Shell syntax that runs nothing itself. Not "case": its first arm can be
  # in the same stage.
  case "${clean%% *}" in
    do|then|else|for|select|done|fi|esac|\[|\[\[) continue ;;
  esac

  # cd commands: always allowed, update effective CWD for subsequent stages
  if [[ "$clean" =~ ^cd[[:space:]]+(.*) || "$clean" == "cd" ]]; then
    cd_target="${BASH_REMATCH[1]:-}"
    cd_target="${cd_target%% *}"   # first arg only
    cd_target="${cd_target%/}"     # strip trailing slash
    if [[ "$cd_target" == /* ]]; then
      effective_cwd="$cd_target"
    elif [[ -n "$cd_target" && "$cd_target" != -* ]]; then
      effective_cwd="$effective_cwd/$cd_target"
    fi
    CWD="$effective_cwd"
    continue
  fi

  if ! matches_allowed "$clean"; then
    all_match=false
    unmatched_stage="$clean"
    break
  fi
done

if [ "$all_match" = true ]; then
  jq -n '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "allow",
      permissionDecisionReason: "All pipeline stages match allowed prefixes, project binaries, or local allowlist"
    }
  }'
  exit 0
fi

# Log unmatched stage to stderr so user can see what needs adding
echo "pipe-stage-permissions: unmatched stage: '$unmatched_stage' — add Bash(${unmatched_stage%% *}:*) to settings.json" >&2

# Fall through to normal permission system
exit 0
