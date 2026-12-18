#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/额度本.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Quota.iconset
cp Resources/Info.plist "$app/Contents/Info.plist"
swift Scripts/icon.swift
iconutil -c icns .build/Quota.iconset -o "$app/Contents/Resources/Quota.icns"
swiftc -enable-bare-slash-regex Sources/*.swift -o "$app/Contents/MacOS/QuotaNotebook"
codesign --force --sign - --entitlements Resources/entitlements.plist --timestamp=none "$app"
codesign --verify --strict --verbose "$app"
echo "构建完成 $app"
