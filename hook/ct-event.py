#!/usr/bin/env python3
"""claude-tracker hook handler.

Invoked by Claude Code hooks as:  ct-event.py <STATE>
Reads the hook JSON payload on stdin and records the session's current
status to ~/.claude-tracker/state/<session_id>.json (one file per session).

STATE is one of: idle | working | permission | waiting | ended
The Swift menu-bar app watches the state directory and renders from it.

Always exits 0 so it can never interfere with the Claude Code session.
"""
import sys
import json
import os
import time
import pathlib

STATE_DIR = pathlib.Path(os.path.expanduser("~/.claude-tracker/state"))


def main() -> None:
    state = sys.argv[1] if len(sys.argv) > 1 else "unknown"

    try:
        data = json.load(sys.stdin)
    except Exception:
        data = {}

    session_id = data.get("session_id") or "unknown"
    cwd = data.get("cwd") or ""

    STATE_DIR.mkdir(parents=True, exist_ok=True)
    path = STATE_DIR / f"{session_id}.json"

    # Session ended cleanly -> remove its file so it drops off the roster.
    if state == "ended":
        try:
            path.unlink()
        except FileNotFoundError:
            pass
        return

    record = {
        "session_id": session_id,
        "cwd": cwd,
        "project": os.path.basename(cwd.rstrip("/")) if cwd else "",
        "state": state,
        "event": data.get("hook_event_name", ""),
        "tool": data.get("tool_name", ""),
        "ts": time.time(),
    }

    # Atomic write: never let the reader see a half-written file.
    tmp = path.with_suffix(".json.tmp")
    with open(tmp, "w") as f:
        json.dump(record, f)
    os.replace(tmp, path)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        # Never fail a hook — a tracker bug must not break Claude Code.
        pass
    sys.exit(0)
