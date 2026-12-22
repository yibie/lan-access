#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
bin=$(swift build -c release --show-bin-path)
app=out/LANAccess.app
d="$app/Contents"
mkdir -p "$d/MacOS" "$d/Helpers"
cp "$bin/LANAccess" "$d/MacOS/"
cp "$bin/LANWorker" "$d/Helpers/"
cat > "$d/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.lanaccess.desktop</string>
<key>CFBundleName</key><string>LAN Access</string>
<key>CFBundleExecutable</key><string>LANAccess</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>NSLocalNetworkUsageDescription</key><string>仅在你主动确认应用或服务检测时，连接指定的局域网设备和端口。</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
</dict></plist>
PLIST
plutil -lint "$d/Info.plist"
codesign -fs - "$d/Helpers/LANWorker"
cp "$bin/LANWorker" "$d/Helpers/LANForeground"
codesign -fs - "$d/Helpers/LANForeground"
cp "$bin/LANAgent" "$d/Helpers/LANAgent"
codesign -fs - "$d/Helpers/LANAgent"
cp "$d/Helpers/LANAgent" out/LANAgent
swiftc -O Sources/ServiceCore/{LifecycleGate,ToolAdapter}.swift Helpers/ToolHost/main.swift -o "$d/Helpers/ToolHost"
mkdir -p "$d/Resources"
cp Helpers/ToolHost/lifetime.cjs "$d/Resources/"
codesign -fs - "$d/Helpers/ToolHost"
codesign -fs - "$app"
codesign --verify --strict --deep "$app"
