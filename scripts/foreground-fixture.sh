#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
d=out/fgqa
mkdir -p "$d"
clang -target arm64-apple-macos15 -c Sources/ProcessRead/process.c -ISources/ProcessRead/include -o "$d/process.o"
printf 'module ProcessRead { header "%s/Sources/ProcessRead/include/ProcessRead.h" export * }\n' "$PWD" > "$d/module.modulemap"
swiftc -swift-version 6 -target arm64-apple-macos15 -I "$d" Sources/ServiceCore/{Inspection,Foreground,Manager,Profiles,Probe,Registry}.swift Tests/Guest/ForegroundCheck.swift "$d/process.o" -o "$d/check"
ditto -c -k --keepParent out/LANAccess.app "$d/app.zip"
swiftc -swift-version 6 -target arm64-apple-macos15 -I "$d" Sources/ServiceCore/{Inspection,Foreground,Manager,Profiles,Probe,Registry}.swift Tests/Guest/ProfileCheck.swift "$d/process.o" -o "$d/profilecheck"
swiftc -swift-version 6 -target arm64-apple-macos15 -I "$d" Sources/ServiceCore/{Inspection,Foreground,Manager,Profiles,Probe,Registry}.swift Tests/Guest/RuntimeCheck.swift "$d/process.o" -o "$d/runtimecheck"
