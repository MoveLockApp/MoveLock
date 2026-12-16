#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p build
work=$(mktemp -d "$PWD/build/dmg.XXXXXX")
mkdir "$work/stage"
./build.sh
for arch in arm64 x86_64; do
 swiftc -target "$arch-apple-macos13.0" -module-cache-path build/cache -O Watch.swift History.swift HistoryWindow.swift Dashboard.swift main.swift -o "build/MoveLock-$arch"
done
lipo -create build/MoveLock-arm64 build/MoveLock-x86_64 -output MoveLock.app/Contents/MacOS/MoveLock
plutil -replace LSMinimumSystemVersion -string 13.0 MoveLock.app/Contents/Info.plist
codesign --force --sign - MoveLock.app
codesign --verify --deep --strict --all-architectures MoveLock.app
ditto --noextattr --noqtn MoveLock.app "$work"/stage/MoveLock.app
cp LICENSE "$work"/stage/LICENSE.txt
cd "$work"
ln -s /Applications stage/Applications
cat > stage/安装说明.txt <<'TXT'
MoveLock 0.3.1  |  macOS 13+  |  Apple Silicon / Intel

1. 将 MoveLock 拖到 Applications（应用程序），然后推出磁盘映像。
2. 从应用程序中打开 MoveLock。此版本为临时签名，未经过 Apple 公证。
   若系统提醒无法验证开发者，请先确认来源和发布页 SHA-256。
   Apple 官方说明 https://support.apple.com/zh-cn/102445
3. 允许蓝牙访问。在“设备与保护”中输入设备蓝牙名称，多个名称用逗号分隔，建议先在系统设置中配对。
4. 开启自动保护，先使用“仅模拟”。确认手机连接后测试离席，在保护历史的“模拟”中核对结果，再选择真实动作。
5. 关闭窗口后应用继续运行。如需登录自启，可在系统设置的“通用”中将安装后的 MoveLock 添加到登录项。

项目及反馈 https://github.com/MoveLockApp/MoveLock
TXT
img=MoveLock-0.3.1-macOS-universal.dmg
hdiutil create -volname 'MoveLock 0.3.1' -srcfolder stage -format UDZO -fs HFS+ -ov "$img"
hdiutil verify "$img" | tail -2
mkdir -p mount
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$PWD/mount" "$img"
trap 'hdiutil detach "$PWD/mount"' EXIT
ls -la mount
test "$(readlink mount/Applications)" = /Applications
codesign --verify --strict --deep --all-architectures mount/MoveLock.app
lipo -archs mount/MoveLock.app/Contents/MacOS/MoveLock
test -x mount/MoveLock.app/Contents/MacOS/MoveLock
cmp stage/MoveLock.app/Contents/MacOS/MoveLock mount/MoveLock.app/Contents/MacOS/MoveLock
shasum -a 256 "$img" | tee "$img.sha256"
ls -lh "$img"
cp "$img" "$img.sha256" ../
