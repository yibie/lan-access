#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
a=out/LANAccessLab.app
mkdir -p "$a/Contents/MacOS" out/la11
swiftc -target arm64-apple-macos15 Sources/ServiceCore/LifecycleGate.swift Sources/ServiceCore/ToolAdapter.swift Tests/Lab/main.swift -o "$a/Contents/MacOS/LANAccessLab"
cat >"$a/Contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.lanaccess.guest.tools</string>
<key>CFBundleExecutable</key><string>LANAccessLab</string>
<key>CFBundleName</key><string>LANAccessLab</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSLocalNetworkUsageDescription</key><string>Test only the isolated guest TCP peer.</string>
</dict></plist>
PLIST
codesign -fs - "$a"
ditto -c -k --keepParent "$a" out/la11/lab.zip
cp Tests/Lab/probe.cjs out/la11/
cp Tests/Lab/lifetime.cjs out/la11/
