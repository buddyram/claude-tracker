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
import subprocess

ROOT = pathlib.Path(os.path.expanduser("~/.claude-tracker"))
STATE_DIR = ROOT / "state"
META_DIR = ROOT / "meta"


def session_tty() -> str:
    """The hook runs detached from the controlling terminal, but an ancestor
    (the `claude` process) is attached to the terminal tab's tty. Walk up the
    process tree to find it."""
    pid = os.getpid()
    for _ in range(14):
        try:
            ppid = int(subprocess.check_output(["ps", "-o", "ppid=", "-p", str(pid)]).strip())
            tty = subprocess.check_output(["ps", "-o", "tty=", "-p", str(pid)]).decode().strip()
        except Exception:
            return ""
        if tty and tty not in ("??", "?"):
            return "/dev/" + tty
        if ppid <= 1:
            return ""
        pid = ppid
    return ""


def ensure_meta(session_id: str, cwd: str) -> None:
    """Record the session's terminal (tty + program) once, so the app can focus
    its window on click. Cheap on every call after the first (existence check)."""
    path = META_DIR / f"{session_id}.json"
    if path.exists():
        return
    META_DIR.mkdir(parents=True, exist_ok=True)
    record = {
        "session_id": session_id,
        "tty": session_tty(),
        "term_program": os.environ.get("TERM_PROGRAM", ""),
        "cwd": cwd,
    }
    tmp = path.with_suffix(".json.tmp")
    with open(tmp, "w") as f:
        json.dump(record, f)
    os.replace(tmp, path)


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

    # Session ended cleanly -> remove its files so it drops off the roster.
    if state == "ended":
        for p in (path, META_DIR / f"{session_id}.json"):
            try:
                p.unlink()
            except FileNotFoundError:
                pass
        return

    ensure_meta(session_id, cwd)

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
