#!/usr/bin/env python3
"""PermissionRequest hook — optionally route tool approvals through the tracker.

Reads ~/.claude-tracker/config.json:
  {"permission_mode": "terminal" | "fallback", "fallback_timeout": 20}

  terminal  (default) -> no-op: exit 0 with no decision, so Claude Code shows
                         its normal in-terminal permission prompt.
  fallback            -> mark the session as awaiting a decision, then poll for
                         an Allow/Deny written by the tracker app for up to
                         fallback_timeout seconds. If you click, emit that
                         decision; if it times out, exit with no decision so the
                         normal terminal prompt appears ("you don't have to").

Fails open: any error exits 0 with no decision (normal prompt). A tracker bug
must never block tools across your sessions.
"""
import sys
import json
import os
import time
import pathlib

ROOT = pathlib.Path(os.path.expanduser("~/.claude-tracker"))
STATE_DIR = ROOT / "state"
DECISIONS_DIR = ROOT / "decisions"
CONFIG = ROOT / "config.json"


def load_config():
    try:
        with open(CONFIG) as f:
            c = json.load(f)
    except Exception:
        c = {}
    return c.get("permission_mode", "terminal"), float(c.get("fallback_timeout", 20))


def write_state(session_id, cwd, tool, state, request_id, awaiting):
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    path = STATE_DIR / f"{session_id}.json"
    record = {
        "session_id": session_id,
        "cwd": cwd,
        "project": os.path.basename(cwd.rstrip("/")) if cwd else "",
        "state": state,
        "event": "PermissionRequest",
        "tool": tool,
        "ts": time.time(),
        "request_id": request_id,
        "awaiting": awaiting,
    }
    tmp = path.with_suffix(".json.tmp")
    with open(tmp, "w") as f:
        json.dump(record, f)
    os.replace(tmp, path)


def main():
    data = json.load(sys.stdin)
    mode, timeout = load_config()
    session_id = data.get("session_id") or "unknown"
    cwd = data.get("cwd") or ""
    tool = data.get("tool_name", "")
    request_id = f"{session_id}-{int(time.time() * 1000)}"

    # PermissionRequest fires only for genuine permission prompts, so this is
    # the accurate red signal. Mark it in BOTH modes (it self-clears when the
    # next PostToolUse/Stop event arrives). Allow/Deny buttons only in fallback.
    write_state(session_id, cwd, tool, "permission", request_id, awaiting=(mode == "fallback"))

    if mode != "fallback":
        return  # terminal-only: let Claude Code show its own prompt

    DECISIONS_DIR.mkdir(parents=True, exist_ok=True)
    decision_path = DECISIONS_DIR / f"{request_id}.json"

    behavior = None
    deadline = time.time() + timeout
    while time.time() < deadline:
        if decision_path.exists():
            try:
                with open(decision_path) as f:
                    behavior = json.load(f).get("behavior")
            except Exception:
                behavior = None
            try:
                decision_path.unlink()
            except FileNotFoundError:
                pass
            break
        time.sleep(0.2)

    # Clear the awaiting flag no matter how it resolved.
    next_state = "working" if behavior == "allow" else "permission"
    write_state(session_id, cwd, tool, next_state, request_id, awaiting=False)

    if behavior in ("allow", "deny"):
        print(json.dumps({
            "hookSpecificOutput": {
                "hookEventName": "PermissionRequest",
                "decision": {"behavior": behavior},
            }
        }))
    # else: timed out -> no decision -> normal terminal prompt appears


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
    sys.exit(0)
