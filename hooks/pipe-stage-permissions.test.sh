#!/usr/bin/env bash
# Checks what pipe-stage-permissions.sh decides. Nothing here is executed:
# each command is only passed to the hook as text.
# Run: bash hooks/pipe-stage-permissions.test.sh

set -uo pipefail
HOOK="$(cd "$(dirname "$0")" && pwd)/pipe-stage-permissions.sh"
failures=0

check() {  # check <allow|none> <command>
  local got
  got=$(jq -n --arg c "$2" '{cwd:"/nonexistent/project",tool_input:{command:$c}}' |
    bash "$HOOK" 2>/dev/null | jq -r '.hookSpecificOutput.permissionDecision')
  if [ "${got:-none}" != "$1" ]; then
    printf 'FAIL want %s, got %s: %q\n' "$1" "${got:-none}" "$2"
    failures=$((failures + 1))
  fi
}

# Destructive commands and wrappers are left to the normal permission flow
while IFS= read -r c; do check none "$c"; done <<'CASES'
cd x && git reset --hard
cd x && git -C ../y checkout -- .
cd x && git stash
cd x && git rebase origin/main
cd x && git switch --discard-changes main
cd x && git branch -D topic
cd x && git worktree remove --force ../wt
cd x && git push --force
cd x && git push -f origin topic
cd x && git push --force-with-lease origin topic
cd x && git push origin --delete topic
cd x && git push origin :topic
cd x && git push origin +topic
cd x && find . -delete
cd x && find . -name '*.o' -exec rm {} ;
cd x && rmdir y
cd x && docker exec c rm -rf /data
ls | xargs rm -rf
ls | xargs touch
cd x && env FOO=1 make
cd x && A=1 timeout 5 make
cd x && A="b c" timeout 5 make
cd x && A='b c' B=2 xargs make
if rm -rf y; then echo z; fi
ls & rm -rf y && true
/bin/rm -rf y | cat
CASES
check none $'ls | cat\nrm -rf y'
check none $'cd x && git \\\n  reset --hard'

# Ordinary compound commands are still approved
while IFS= read -r c; do check allow "$c"; done <<'CASES'
cd x && git status
cd x && git merge-base main HEAD
cd x && git push -u origin topic
cd x && git push origin main
cd x && git branch --show-current
cd x && git log --format=%h | head -5
cd x && find . -name '*.md' | sort
cd x && gh run watch 1
cat .env.example | wc -l
/opt/homebrew/opt/llvm/bin/llvm-objdump x | head
CASES

[ "$failures" -eq 0 ] && echo "all checks passed"
exit "$((failures > 0))"
