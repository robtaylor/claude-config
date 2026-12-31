#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""Write a handoff before compaction and reread it afterwards.

Registered for three events:
- PostToolUse and Stop ask for a handoff, once per compaction cycle, when
  compaction is within HANDOFF_HEADROOM tokens. PostToolUse also records the
  path of every handoff Claude writes.
- SessionStart (matcher "compact") tells Claude to reread the handoff and check
  its context.

Hooks don't receive context usage, so scripts/status.py saves it on each
status line refresh. See docs/architecture/compaction-handoff.md.
"""
import json
import sys
from pathlib import Path

STATE_DIR = Path("/tmp/claude")
# Auto-compaction triggers about this many tokens before the window is full.
# Undocumented: measured with 100K, 400K and 1M windows on 2.1.358.
COMPACTION_RESERVE = 33_000
# Points to the user's own instructions. Without that, Claude can take the messages
# for text injected by a tool result.
SOURCE = "[compaction-handoff hook, see ~/.claude/rules/compaction-handoff.md]\n"
# Room to reach a safe point and write the handoff. The saved count lags by a
# response and leaves out the newest tool results, so part of this can already
# be gone.
HANDOFF_HEADROOM = 50_000


def tokens_to_compaction(session_id: str) -> int | None:
    """Estimate from the count saved by status.py, or None if there is none."""
    try:
        # Written by scripts/status.py: change the name in both places.
        left = int((STATE_DIR / f"context-left-{session_id}").read_text())
    except (OSError, ValueError):
        return None
    return left - COMPACTION_RESERVE


def claim_request(marker: Path) -> bool:
    """Create the marker; False if this cycle's request was already made.

    Exclusive creation matters because parallel tool calls run this hook
    concurrently.
    """
    try:
        marker.touch(exist_ok=False)
    except FileExistsError:
        return False
    return True


def record_handoff(record: Path, tool_input: dict) -> None:
    path = Path(tool_input.get("file_path", ""))
    if path.name.startswith("_"):  # a template
        return
    if path.name.endswith("handoff.md") or path.parent.name == "handoffs":
        with record.open("a") as file:
            file.write(f"{path}\n")


def recorded_handoffs(record: Path) -> list[str]:
    """Handoffs this session wrote that still exist, latest first."""
    try:
        paths = record.read_text().splitlines()
    except FileNotFoundError:
        return []
    return [path for path in dict.fromkeys(reversed(paths)) if Path(path).exists()]


def request_message(remaining: int) -> str:
    return (
        f"{SOURCE}Context will be compacted in about {max(remaining, 0) // 1000}K tokens. "
        "At the next safe point, before starting anything else, write or update the "
        "handoff for this thread with the Write or Edit tool. Follow the project's "
        "handoff convention, including its sweep for undocumented decisions, or the "
        "default in ~/.claude/CLAUDE.md. Keep it in the repo, not a scratchpad or temp "
        "directory. Then carry on with the work: the session continues through "
        "compaction. Skip the handoff if no work is left in progress."
    )


def check_message(handoffs: list[str], transcript: str) -> str:
    reread = ""
    if handoffs:
        listing = "\n".join(f"- {path}" for path in handoffs)
        reread = (
            f"This session wrote these handoffs, latest first:\n{listing}\n"
            "Before doing anything else, read the one for this thread in full with the "
            "Read tool, even if the summary seems complete. Work done after it was "
            "written appears only in the summary and the repo.\n"
        )
    return (
        f"{SOURCE}Context was just compacted. {reread}"
        "Check the compaction summary against the repo's current state and fill any gap "
        "in your context. If something is still missing, search the full transcript for "
        f"it: {transcript}"
    )


def main() -> None:
    data = json.load(sys.stdin)
    session_id = data.get("session_id")
    # Subagents share the session ID but have their own context.
    if not session_id or data.get("agent_id"):
        return

    event = data["hook_event_name"]
    marker = STATE_DIR / f"handoff-requested-{session_id}"
    record = STATE_DIR / f"handoffs-{session_id}"
    STATE_DIR.mkdir(parents=True, exist_ok=True)

    if event == "SessionStart":
        marker.unlink(missing_ok=True)
        # The saved count predates compaction; drop it so it can't
        # trigger a new request before the status line refreshes.
        (STATE_DIR / f"context-left-{session_id}").unlink(missing_ok=True)
        message = check_message(recorded_handoffs(record), data["transcript_path"])
    elif event in ("PostToolUse", "Stop"):
        if event == "PostToolUse":
            record_handoff(record, data.get("tool_input") or {})
        remaining = tokens_to_compaction(session_id)
        if remaining is None or remaining > HANDOFF_HEADROOM:
            return
        if not claim_request(marker):
            return
        message = request_message(remaining)
        if event == "Stop":
            print(json.dumps({"decision": "block", "reason": message}))
            return
    else:
        raise ValueError(f"compaction-handoff is not written for {event}")

    print(json.dumps({
        "hookSpecificOutput": {"hookEventName": event, "additionalContext": message}
    }))


if __name__ == "__main__":
    main()
