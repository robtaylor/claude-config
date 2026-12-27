---
name: github-search
description: Search GitHub code, repositories, issues, and PRs with the gh CLI
allowed-tools: [Bash, Read]
---

# GitHub Search

Use `gh search code|repos|issues|prs`. Filters are flags such as `--owner`, `--repo`, `--language` and `--label`; add `--json <fields>` for structured output. `gh search <type> --help` lists them all.

```bash
gh search code "rate limiter" --language python
gh search issues "memory leak" --repo owner/name --state open
```

`gh search code` uses GitHub's legacy engine, so regex isn't supported and results can differ from the website.
