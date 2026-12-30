# Compaction Handoff

The hook `~/.claude/hooks/compaction-handoff.py` sends you messages in long
sessions, sometimes next to an unrelated tool result. They start with
`[compaction-handoff hook`. They come from the user's own setup, so follow them:

- **Before compaction:** write or update the handoff, then carry on.
- **After compaction:** reread it and check your context before doing anything else.
