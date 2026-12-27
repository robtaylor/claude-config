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

# Every line and stage has to be on the allowlist
check none $'ls | cat\n/opt/evil/run'
check none $'ls | cat\nunlisted-tool --go'
check none $'ls # it\'s here\n/opt/evil/run | cat'
check none $'echo \\\' | cat\n/opt/evil/run'
check none $'cat <<X | wc -l\nls it\'s\nX\n/opt/evil/run'
check none $'ls | cat # note \\\n/opt/evil/run'
check none $'ls | echo \\\\\n/opt/evil/run'
check none $'ls | echo "a\n# "; /opt/evil/run; echo "\nb"'
check none $'ls | echo "a\n# "; rm -rf y; echo "\nb"'
check none $'X="a ls\n" /opt/evil/run | cat'
check none 'X=a"b ls" /opt/evil/run | cat'
check none 'ls | idle-tool'
check none 'ls & /opt/evil/run && true'
check none 'if /opt/evil/run; then ls; fi'
check none 'while ! /opt/evil/run; do ls; done'
check none 'case x in x) /opt/evil/run;; esac'

# Substitutions are never approved, wherever they are
check none 'cd $(/opt/evil/run) && ls'
check none 'for f in $(/opt/evil/run); do ls; done'
check none '[ -n "$(/opt/evil/run)" ] && ls'
check none 'if [ `/opt/evil/run` ]; then ls; fi'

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
check allow $'cd x\nls | head\ngit status'
check allow $'for f in a b; do\n  echo "$f"  # it\'s fine\ndone'
check allow $'if [ -f a ]; then\n  cat a\nfi'
check allow $'git log \\\n  --oneline | head'
check allow $'git log --grep="a\nb" | head'
check allow 'if ! ls; then cat a; fi'
check allow 'A=1 B="x y" make | tail'
check allow $'# list\nls | head'
check allow 'make 2>&1 | tee log'
check allow 'make &> log; tail log'
check allow 'make & wait; ls'

[ "$failures" -eq 0 ] && echo "all checks passed"
exit "$((failures > 0))"
