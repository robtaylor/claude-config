#!/usr/bin/env bash
# Stop hook: stamps current time so the status line can show "Xs ago".
input=$(cat)
session_id=$(printf '%s' "$input" | jq -r '.session_id // empty')
[ -z "$session_id" ] && exit 0
mkdir -p /tmp/claude
date +%s > "/tmp/claude/last-msg-${session_id}"
