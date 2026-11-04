# Forked-deps integration-branch workflow

When a vendored upstream submodule needs a patch we don't want to wait
on upstream review for, the routine below decouples our build from
upstream's review cycle while keeping every fix small and PR-able
upstream.

## Why

For projects that vendor IP/code we don't own:

- We want to PR every fix back upstream — single-purpose branches, easy
  for the maintainer to review, and one less divergent fork to carry.
- We can't block our build on upstream review.

The split:

- **Per-fix branches** (one per logical change) are the unit we PR
  upstream.
- **`<project>-integration`** is the branch that combines every
  in-flight fix on top of the latest upstream `main`. Our submodule
  pointer tracks this branch, so the local build sees all fixes
  immediately.

When upstream merges a per-fix branch, drop it from the integration
branch and rebase the rest. When the integration branch becomes empty,
repoint the submodule at upstream `main` directly.

## Conventions

### Remote naming (inside the submodule)

```
origin     → your fork (https://github.com/<you>/<repo>.git)
upstream   → the project you forked
```

`gh repo fork --remote --remote-name=fork` followed by
`git remote rename origin upstream && git remote rename fork origin`
gets you here.

### Branch naming (in the fork)

| Branch                          | Purpose                                                                                          |
| ------------------------------- | ------------------------------------------------------------------------------------------------ |
| `<topic>-<short-description>`   | One per upstream PR. Single logical change.                                                      |
| `<project>-integration`         | Integration of every in-flight per-fix branch on top of upstream `main`. Submodule tracks this. |
| `main`                          | Mirrors upstream `main`. Never push from your fork.                                              |

Use a project-specific prefix for the integration branch (e.g.
`apitronix-integration`, `jacquard-integration`) so multiple consumers
of the same forked repo don't collide.

### `.gitmodules`

```ini
[submodule "deps/<repo>"]
    path = deps/<repo>
    url = https://github.com/<you>/<repo>.git
    branch = <project>-integration
```

The `branch =` line lets `git submodule update --remote deps/<repo>`
fast-forward to the integration tip without remembering the SHA.

## Workflow

### Adding a new fix (dep already forked)

```bash
# 1. Branch off upstream main and write the fix.
cd deps/<repo>
git fetch upstream
git checkout -b <topic>-<short-description> upstream/main
# … edit, test, commit …

# 2. Open the PR upstream.
git push -u origin <topic>-<short-description>
gh pr create --repo <upstream-owner>/<repo> --base main \
    --head <you>:<topic>-<short-description> \
    --title "..." --body "..."

# 3. Fold into the integration branch and push.
git checkout <project>-integration
git merge --no-ff <topic>-<short-description>     # merge commit names the PR
git push origin <project>-integration

# 4. Bump parent's submodule pointer.
cd ../..
git submodule update --remote deps/<repo>
git add deps/<repo>
git commit -m "deps(<repo>): fold <topic> integration"
```

### First-time setup (dep not yet forked)

```bash
cd deps/<repo>
gh repo fork --remote --remote-name=fork
git remote rename origin upstream
git remote rename fork origin
git checkout -b <project>-integration upstream/main
git push -u origin <project>-integration

cd ../..
# Edit .gitmodules: change url to fork, add 'branch = <project>-integration'.
git submodule sync deps/<repo>
```

Then continue with the per-fix workflow above.

**Common gotcha:** between the per-fix commit and `git checkout -b`
for the integration branch, `gh repo fork --remote` can leave HEAD at
upstream main rather than at your per-fix commit. Always verify with
`git log --oneline -3` before branching, or just explicitly check out
the per-fix branch first (`git checkout <topic>-<short-description> &&
git checkout -b <project>-integration`).

### When upstream merges a per-fix branch

```bash
cd deps/<repo>
git fetch upstream

# Rebase integration onto the new upstream main; merged commits drop out.
git checkout <project>-integration
git rebase upstream/main

git push --force-with-lease origin <project>-integration

git push origin --delete <topic>-<short-description>
git branch -D <topic>-<short-description>

cd ../..
git submodule update --remote deps/<repo>
git add deps/<repo>
git commit -m "deps(<repo>): pick up upstream merge of <topic>"
```

### When the integration branch becomes empty

If `git log upstream/main..<project>-integration` is empty, repoint at
upstream:

```ini
# .gitmodules
[submodule "deps/<repo>"]
    path = deps/<repo>
    url = https://github.com/<upstream-owner>/<repo>.git
    branch = main
```

`git submodule sync deps/<repo>` and commit. Keep the fork on GitHub
for next time.

## Watching outstanding PRs

Quick sweep across every forked dep in a repo:

```bash
for d in deps/*/; do
    upstream=$(git -C "$d" remote get-url upstream 2>/dev/null) || continue
    repo=$(echo "$upstream" | sed -E 's|.*github.com[/:]([^/]+/[^/.]+)(\.git)?|\1|')
    echo "=== $d → $repo ==="
    gh pr list --repo "$repo" --author "@me" --state open
done
```

Promote to a `bin/check-vendored-prs.sh` once you have more than one
or two outstanding fixes. A scheduled GitHub Action that posts the
summary to a channel/issue once a week works for genuine
out-of-band watching.
