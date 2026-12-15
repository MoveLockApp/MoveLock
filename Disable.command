#!/bin/zsh
set -eu
label=app.movelock.desktop
domain=gui/$UID
if launchctl print "$domain/$label" >/dev/null 2>&1; then
  launchctl bootout "$domain/$label"
fi
rm -f "$HOME/Library/LaunchAgents/$label.plist"
echo "已取消登录常驻"
