#!/bin/zsh
set -eu
cd "${0:A:h}"
label=app.movelock.desktop
domain=gui/$UID
agent="$HOME/Library/LaunchAgents/$label.plist"
exe="$PWD/MoveLock.app/Contents/MacOS/MoveLock"
[[ -x "$exe" ]] || { echo "请先运行 ./build.sh 构建 MoveLock"; exit 1; }
if launchctl print "$domain/$label" >/dev/null 2>&1; then
  echo "常驻已开启"
  exit 0
fi
if pgrep -x -u "$UID" MoveLock >/dev/null; then
  echo "请先从菜单栏退出已打开的 MoveLock，再运行此脚本。"
  exit 1
fi
mkdir -p "$HOME/Library/LaunchAgents"
plutil -create xml1 "$agent"
plutil -insert Label -string "$label" "$agent"
plutil -insert ProgramArguments -array "$agent"
plutil -insert ProgramArguments.0 -string "$exe" "$agent"
plutil -insert KeepAlive -bool YES "$agent"
plutil -insert RunAtLoad -bool YES "$agent"
plutil -lint "$agent"
launchctl bootstrap "$domain" "$agent"
echo "已启动并设置登录常驻"
