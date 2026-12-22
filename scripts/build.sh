#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${APP_VERSION:-0.1.0}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
SIGN_ARGS=(--force --sign "$SIGN_IDENTITY")
if [ "$SIGN_IDENTITY" != "-" ]; then
  SIGN_ARGS+=(--options runtime --timestamp)
fi

swift build -c release
bin=$(swift build -c release --show-bin-path)
app=out/LANAccess.app
d="$app/Contents"
rm -rf "$app"
mkdir -p "$d/MacOS" "$d/Helpers" "$d/Resources/en.lproj" "$d/Resources/zh-Hans.lproj"
cp "$bin/LANAccess" "$d/MacOS/"
cp "$bin/LANWorker" "$d/Helpers/"
cat > "$d/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.lanaccess.desktop</string>
<key>CFBundleName</key><string>LAN Access</string>
<key>CFBundleExecutable</key><string>LANAccess</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>${VERSION}</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
<key>NSLocalNetworkUsageDescription</key><string>LAN Access requests Local Network access so managed local AI tools can reach devices on your LAN when explicitly started.</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>15.0</string>
</dict></plist>
PLIST
plutil -lint "$d/Info.plist"

cat > "$d/Resources/en.lproj/InfoPlist.strings" <<'STR'
"NSLocalNetworkUsageDescription" = "LAN Access requests Local Network access so managed local AI tools can reach devices on your LAN when explicitly started.";
STR
cat > "$d/Resources/zh-Hans.lproj/InfoPlist.strings" <<'STR'
"NSLocalNetworkUsageDescription" = "LAN Access 需要本地网络权限，以便你显式启动的受管 AI 工具访问局域网设备与端口。";
STR

codesign "${SIGN_ARGS[@]}" "$d/Helpers/LANWorker"
cp "$bin/LANWorker" "$d/Helpers/LANForeground"
codesign "${SIGN_ARGS[@]}" "$d/Helpers/LANForeground"
cp "$bin/LANAgent" "$d/Helpers/LANAgent"
codesign "${SIGN_ARGS[@]}" "$d/Helpers/LANAgent"
cp "$d/Helpers/LANAgent" out/LANAgent
swiftc -O Sources/ServiceCore/{LifecycleGate,ToolAdapter}.swift Helpers/ToolHost/main.swift -o "$d/Helpers/ToolHost"
cp Helpers/ToolHost/lifetime.cjs "$d/Resources/"
codesign "${SIGN_ARGS[@]}" "$d/Helpers/ToolHost"
codesign "${SIGN_ARGS[@]}" "$app"
codesign --verify --strict --deep "$app"
