#!/bin/bash
# Build ClaudeTracker, install it as a menu-bar .app in ~/Applications, and
# register a LaunchAgent so it starts at login (and restarts if it crashes).
# Re-runnable: run again to upgrade after code changes.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HOME/Applications/ClaudeTracker.app"
LABEL="com.claudetracker.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

echo "==> Building release binary"
swift build -c release --package-path "$HERE"
BIN="$(swift build -c release --package-path "$HERE" --show-bin-path)/ClaudeTracker"

echo "==> Stopping any running instance"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -x ClaudeTracker 2>/dev/null || true

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ClaudeTracker"
cp "$HERE/packaging/Info.plist" "$APP/Contents/Info.plist"

echo "==> Installing LaunchAgent -> $PLIST"
mkdir -p "$HOME/Library/LaunchAgents"
sed "s#__APP__#$APP#g" "$HERE/packaging/agent.plist.template" > "$PLIST"

echo "==> Loading LaunchAgent (starts it now)"
launchctl bootstrap "gui/$(id -u)" "$PLIST"
launchctl kickstart -k "gui/$(id -u)/$LABEL"

echo
echo "Done. ClaudeTracker is running and will launch at login."
echo "  Upgrade later:  $HERE/install.sh"
echo "  Uninstall:      launchctl bootout gui/$(id -u)/$LABEL; rm -rf '$APP' '$PLIST'"
