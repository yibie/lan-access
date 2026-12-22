#!/bin/bash
set -eu
cd "$(dirname "$0")"
a=out/five/LANProbe.app
d="$a/Contents"
mkdir -p "$d/MacOS" "$d/Helpers"
cat > "$d/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.lanaccess.experiment.probe</string>
<key>CFBundleExecutable</key><string>LANProbe</string>
<key>CFBundleName</key><string>LANProbe</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSLocalNetworkUsageDescription</key><string>Test the isolated VM peer and compare helper process connectivity.</string>
</dict></plist>
PLIST
export MACOSX_DEPLOYMENT_TARGET=15.0
swiftc -target arm64-apple-macos15.0 five/main.swift -o out/five/Helper
swiftc -target arm64-apple-macos15.0 -D HOST five/main.swift -o "$d/MacOS/LANProbe"
codesign -fs - out/five/Helper
codesign -fs - "$a"
codesign --verify --strict --deep "$a"
ditto -c -k --keepParent "$a" out/five/probe.zip
cp "$(command -v node)" five/test.js five/test.py out/five/
