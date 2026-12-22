#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out/inspect
d=out/inspect
clang -target arm64-apple-macos15 -c Sources/ProcessRead/process.c -ISources/ProcessRead/include -o "$d/process.o"
printf 'module ProcessRead { header "%s/Sources/ProcessRead/include/ProcessRead.h" export * }\n' "$PWD" > "$d/module.modulemap"
swiftc -target arm64-apple-macos15 -I "$d" Sources/ServiceCore/Inspection.swift Tests/Guest/main.swift "$d/process.o" -o "$d/check"
a=$d/Secret.app
mkdir -p "$a/Contents/"{Helpers,MacOS}
clang -target arm64-apple-macos15 Tests/Guest/fixture.c -o "$a/Contents/MacOS/Secret"
cp "$a/Contents/MacOS/Secret" "$a/Contents/Helpers/Daemon"
echo '<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>org.fixture.secret</string><key>CFBundleExecutable</key><string>Secret</string><key>CFBundlePackageType</key><string>APPL</string></dict></plist>' > "$a/Contents/Info.plist"
codesign -fs - "$a/Contents/Helpers/Daemon"
codesign -fs - "$a"
ditto -c -k --keepParent "$a" "$d/fixture.zip"
