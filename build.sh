#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p MoveLock.app/Contents/{MacOS,Resources} build/MoveLock.iconset
for size in 16 32 128 256 512; do
    base="build/MoveLock.iconset/icon_${size}x${size}"
    sips -z "$size" "$size" Assets/MoveLock.png --out "$base.png" >/dev/null
    sips -z "$((size*2))" "$((size*2))" Assets/MoveLock.png --out "$base@2x.png" >/dev/null
done
iconutil -c icns build/MoveLock.iconset -o MoveLock.app/Contents/Resources/MoveLock.icns
cp build/MoveLock.iconset/icon_128x128.png MoveLock.app/Contents/Resources/DashboardLogo.png
cp -R Localization/*.lproj MoveLock.app/Contents/Resources/
swiftc -module-cache-path build/cache -O Watch.swift History.swift HistoryWindow.swift Dashboard.swift main.swift -o MoveLock.app/Contents/MacOS/MoveLock
cat > MoveLock.app/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleIdentifier</key><string>app.movelock.desktop</string>
<key>CFBundleName</key><string>MoveLock</string>
<key>CFBundleExecutable</key><string>MoveLock</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>MoveLock.icns</string>
<key>CFBundleShortVersionString</key><string>0.3.0</string>
<key>CFBundleVersion</key><string>3</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>检测手机是否在附近，配合键鼠空闲时间判断离席。</string>
</dict></plist>
PLIST
plutil -lint MoveLock.app/Contents/Info.plist
codesign --force --sign - MoveLock.app
codesign --verify --strict MoveLock.app
