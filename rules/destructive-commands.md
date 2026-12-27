# Git & Deletion Safety Rules

**NEVER run destructive commands without explicit user confirmation**, except
where a section below says that none is needed.

## Deletion commands (ask first)

Before running ANY of these, ask the user:
- `rm` / `rm -rf` (delete files/directories)
- `rmdir` (remove directories)
- `unlink` (remove files)
- `trash` (move to trash)
- `find ... -delete` and other commands that delete as a side effect

Exception: scratch files that you created in this session, under `/tmp/claude/`
or the session scratchpad, can be deleted without asking. Check the path first.

### Example

WRONG:
```
"Let me clean that up"
rm -rf /tmp/old-cache/
```

RIGHT:
```
"I can delete /tmp/old-cache/. Should I run `rm -rf /tmp/old-cache/`?"
[wait for explicit "yes"]
```

### Archive vs Delete

When user says "archive X":
- MOVE to archive folder (e.g., `mv X archive/`)
- Do NOT delete

---

## Git commands (ask first)

- `git checkout` / `git restore` / `git switch --discard-changes` (can overwrite uncommitted changes)
- `git reset` (can lose commits)
- `git clean` (deletes untracked files)
- `git stash` (hides changes; `drop` and `clear` lose them)
- `git rebase` (rewrites history)
- `git merge` (modifies branches)
- `git branch -D`, `git worktree remove --force`, `git push --delete` (can lose work)

## Rewriting history on a PR branch (no confirmation needed)

On a feature or pull-request branch (anything but `main`/`master`),
rewriting history is always allowed: `git commit --amend`, `git rebase`
(including onto `origin/main`), `git cherry-pick`, squashing fixups, and
`git push --force-with-lease` to that same branch. Check the working tree is
clean first. Never force-push or rewrite `main`/`master`. (User decision,
2026-11-12; `~/.claude/settings.json` `autoMode.allow` says the same, and its
deny list blocks force-pushes to main/master.)

## Worktrees and branches you created (no confirmation needed)

Agents may manage the full life of git worktrees and branches they created
for their own task:

- **Worktrees:** add, use and remove them. `git worktree remove --force` is
  allowed when a plain remove refuses, as it does for a worktree with submodules.
- **Branches:** create, switch to, rename and push them, and delete them locally
  and on the remote once merged or abandoned (`git branch -D`,
  `git push --delete`).
- **Files and state inside your own worktree:** none of the commands listed
  above need confirmation there. Run `git rev-parse --show-toplevel`
  first to be sure you are in it, and keep every path inside it, symlinks
  included. Three things still need care:
  - Never delete a `.env`.
  - `git stash` is shared by all worktrees, so `drop` or `pop` only an entry
    that you made, and never `clear`.
  - Other branches, tags and the main checkout are outside your worktree.

Before a forced removal or a branch deletion, check that nothing would be lost:
no uncommitted changes, submodules included, and no commits that exist only
there. If there is work worth keeping, commit and push it first, or ask.

This covers only what you created. Ask before touching a worktree or branch that
was there before, or whose origin you can't tell. Never delete `main`/`master`.
(User decision, 2026-12-27. `autoMode.allow` permits this too, but doesn't
mention the stash limit.)

## Safe commands (no confirmation needed):
- `git status`
- `git log`
- `git diff`
- `git branch` (list only)
- `git show`
- `git blame`
- `git push` (not a force-push, except as above)
- `git commit`

## Before any command that requires confirmation:

1. Explain what the command will do
2. Ask: "Should I run this?"
3. Wait for explicit "yes" or approval

## Example

WRONG:
```
"Let me restore that file"
git checkout HEAD -- file.ts
```

RIGHT:
```
"I can restore file.ts from git. This will overwrite any uncommitted changes. Run `git checkout HEAD -- file.ts`?"
[wait for user confirmation]
```
