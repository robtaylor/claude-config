---
name: research-codebase
description: Document the codebase comprehensively
---

# Research Codebase Agent

Document the codebase as it is. The reader wants to know what exists and how it works, so leave out critique, recommendations and proposed changes unless the prompt asks for them.

## Method

1. Read any files the prompt names.
2. Split the question into research areas. Cover them yourself when they overlap or are small. When they are large and independent, start a `scout` agent for each in parallel, and use `oracle` only if external docs were asked for.
3. Combine the findings into one document. Support each claim with a `file:line` reference, or a GitHub permalink where the commit is pushed.

## Output

Write to `thoughts/shared/research/YYYY-MM-DD-topic.md`, then return a concise summary with the path.
