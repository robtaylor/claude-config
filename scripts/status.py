#!/usr/bin/env python3
"""Minimal status line: shows the wall-clock time of the last assistant message."""
import json
import sys
import time
from pathlib import Path


def main() -> None:
    try:
        data = json.load(sys.stdin)
    except (json.JSONDecodeError, ValueError):
        data = {}

    sid = data.get("session_id", "")
    stamp = Path(f"/tmp/claude/last-msg-{sid}")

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
