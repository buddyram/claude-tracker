# claude-tracker

A small macOS app that shows the live status of every running Claude Code
session at a glance — as a cluster of colored dots pinned to the corner of your
screen, plus a menu-bar glyph.

| Dot | State | Meaning |
|-----|-------|---------|
| 🔵 pulsing blue | `working` | actively running a turn / tool |
| 🔴 blinking red **!** | `permission` | waiting for you to approve a tool |
| 🟠 breathing amber | `waiting` | idle, waiting for your next prompt |
| 🟢 solid green | `idle` | turn finished, nothing pending |

- **Click a dot** to jump to that session's terminal window/tab.
- The **menu-bar glyph** shows the aggregate (highest-priority state across all
  sessions) plus a session count. Its menu has the permission-mode toggle,
  show/hide, and quit.
- The floating **dots** sit in the bottom-right corner, wrap into a 3-column
  grid as sessions stack up, and stay above other windows.

Requires macOS 13+. Works with Apple Terminal and iTerm2 (for click-to-focus).

## How it works

```
Claude Code session ──hooks──> hook/*.py ──writes──> ~/.claude-tracker/state/<session_id>.json
                                                              │
                                          0.5s poll ──────────┘
                                                              ▼
                                              AppKit NSStatusItem + floating panel
```

Claude Code [hooks](https://code.claude.com/docs/en/hooks) fire on lifecycle
events. Each runs a small Python script that reads the hook's JSON payload
(`session_id`, `cwd`, …) on stdin and atomically writes a per-session status
file. The app polls that directory and renders. Nothing leaves your machine.

State mapping:

| Hook event | State |
|------------|-------|
| `SessionStart` | `idle` |
| `UserPromptSubmit`, `PreToolUse`, `PostToolUse` | `working` |
| `PermissionRequest` | `permission` |
| `Notification` (matcher `idle_prompt`) | `waiting` |
| `Stop` | `idle` |
| `SessionEnd` | removes the session |

The `PermissionRequest` hook is used for the red state because it fires *only*
for genuine permission prompts and self-clears on the next event. Because
`SessionEnd` isn't delivered on crashes/`SIGKILL`, the app also garbage-collects
any session with no events for 30 minutes.

## Approving permissions from the tracker

A **Permissions** toggle in the menu switches between two modes (stored in
`~/.claude-tracker/config.json`, read live by the hook):

- **Terminal only** (default) — prompts appear in the terminal as usual; the
  tracker just shows the red state.
- **Approve here** — the `PermissionRequest` hook pauses the session and shows
  ✓/✗ buttons on that dot. If you don't click within `fallback_timeout` seconds
  (default 20), the hook bows out and the normal terminal prompt appears — so
  the tracker is optional, never required.

The hook fails open: any error leaves the normal terminal prompt. Approving a
prompt that is *already* on screen isn't possible — the decision is made
synchronously inside the hook, before the prompt would render.

## Setup

1. **Install the hooks** — merge the entries from `hook/settings.snippet.json`
   into your `~/.claude/settings.json` under `"hooks"`, replacing
   `/ABSOLUTE/PATH/TO/claude-tracker` with wherever you cloned this. If you
   already have hooks for an event (e.g. `SessionStart`), add to its array
   rather than replacing it.

2. **Build & install the app** (menu-bar app, launch-at-login):
   ```sh
   cd app
   ./install.sh
   ```
   This builds a release `~/Applications/ClaudeTracker.app` and registers a
   LaunchAgent so it starts at login (and restarts on crash, but stays quit if
   you quit it). Re-run `install.sh` to upgrade after changes.

   To just run it once without installing:
   ```sh
   cd app && swift build -c release && ./.build/release/ClaudeTracker
   ```

   Uninstall:
   ```sh
   launchctl bootout gui/$(id -u)/com.claudetracker.app
   rm -rf ~/Applications/ClaudeTracker.app ~/Library/LaunchAgents/com.claudetracker.app.plist
   ```

## Privacy

Everything is local. The hooks write small JSON files under `~/.claude-tracker/`
(session id, working directory, state, terminal tty) and the app reads them.
There is **no network access and no telemetry** — nothing is sent anywhere. To
remove all trace, uninstall (above) and `rm -rf ~/.claude-tracker`, then delete
the hook entries from `~/.claude/settings.json`.

Click-to-focus uses AppleScript to activate your terminal, so macOS will ask
once for permission to control Terminal/iTerm (System Settings → Privacy &
Security → Automation).

## License

MIT — see [LICENSE](LICENSE).
