#!/usr/bin/env python3
"""Minimal status line: shows the wall-clock time of the last assistant message.

Also saves context usage for hooks/compaction-handoff.py, because the status
line receives it and hooks don't.
"""
import json
import sys
import time
from pathlib import Path

STATE_DIR = Path("/tmp/claude")


def save_context_left(data: dict, sid: str) -> None:
    """Save how many tokens are left in the auto-compact window."""
    context = data.get("context_window") or {}
    used = context.get("total_input_tokens")
    pct = context.get("used_percentage")
    if not (sid and used and pct):
        return
    # The window size isn't given, but used_percentage is relative to it.
    left = int(used * 100 / pct - used)
    try:
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        # Read by hooks/compaction-handoff.py: change the name in both places.
        (STATE_DIR / f"context-left-{sid}").write_text(str(left))
    except OSError:
        pass  # the status line must still print


def main() -> None:
    try:
        data = json.load(sys.stdin)
    except (json.JSONDecodeError, ValueError):
        data = {}

    sid = data.get("session_id", "")
    save_context_left(data, sid)
    stamp = STATE_DIR / f"last-msg-{sid}"

    if stamp.exists():
        try:
            ts = int(stamp.read_text().strip())
            print(f"↳ {time.strftime('%H:%M', time.localtime(ts))}")
            return
        except (ValueError, OSError):
            pass

    print("↳ —")


if __name__ == "__main__":
    main()
