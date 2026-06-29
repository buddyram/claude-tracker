# claude-tracker

A personal macOS menu-bar app that shows the live status of every running
Claude Code session at a glance.

| Dot | State | Meaning |
|-----|-------|---------|
| 🔵 pulsing blue | `working` | actively running a turn / tool |
| 🔴 blinking red | `permission` | waiting for you to approve a tool |
| 🟠 breathing amber | `waiting` | idle, waiting for your next prompt |
| 🟢 solid green | `idle` | turn finished, nothing pending |
| ⚪️ gray | `stale` | no events for a while (maybe dead) |

The menu-bar icon shows the **aggregate** (highest-priority state across all
sessions) plus a count of sessions needing attention. Click it for the session
list, or open a detachable floating window for a persistent view.

## How it works

```
Claude Code session ──hook──> hook/ct-event.py ──writes──> ~/.claude-tracker/state/<session_id>.json
                                                                   │
                                              0.5s poll ───────────┘
                                                                   ▼
                                                          SwiftUI MenuBarExtra + Window
```

Claude Code [hooks](https://code.claude.com/docs/en/hooks) fire on lifecycle
events. Each one runs `hook/ct-event.py <state>`, which reads the hook's JSON
payload (`session_id`, `cwd`, ...) on stdin and atomically writes a small status
file. The app polls the state directory and renders.

State mapping:

| Hook event | State written |
|------------|---------------|
| `SessionStart` | `idle` |
| `UserPromptSubmit`, `PreToolUse`, `PostToolUse` | `working` |
| `Notification` (matcher `permission_prompt`) | `permission` |
| `Notification` (matcher `idle_prompt`) | `waiting` |
| `Stop` | `idle` |
| `SessionEnd` | removes the session file |

Because `SessionEnd` is not delivered on crashes/`SIGKILL`, the app also
garbage-collects any session file with no events for 30 minutes.

## Approving permissions from the tracker

A **Permissions** toggle in the menu switches between two modes
(stored in `~/.claude-tracker/config.json`, read live by the hook):

- **Terminal only** (default) — permission prompts appear in the terminal as
  usual; the tracker just shows the red "needs permission" state.
- **Approve here** — the `PermissionRequest` hook (`hook/ct-permission.py`)
  pauses the session and surfaces ✓/✗ buttons on that session in the tracker.
  Click to allow/deny. If you don't click within `fallback_timeout` seconds
  (default 20), the hook exits without a decision and the normal terminal
  prompt appears — so the tracker is optional, never required.

The hook fails open: any error exits with no decision, leaving the normal
terminal prompt. Approving a prompt that is *already* visible in the terminal
isn't possible — the decision is made synchronously inside the hook, before the
prompt would render.

## Setup

1. **Hooks** — merge the entries from `hook/settings.snippet.json` into your
   `~/.claude/settings.json` under `"hooks"` (already done if you set this up
   interactively). Each command points at the absolute path of `ct-event.py`.

2. **Build & run the app:**
   ```sh
   cd app
   swift build -c release
   ./.build/release/ClaudeTracker
   ```
   It runs as a menu-bar-only app (no Dock icon). Quit from the menu.

Requires macOS 13+.
