#!/bin/bash
# Builds BetterFinder.app in this folder. Usage: ./build.sh [--install]
set -euo pipefail
cd "$(dirname "$0")"
APP=BetterFinder.app

swift build -c release
BIN="$(swift build -c release --show-bin-path)/BetterFinder"

# Version: builds are ordered by build time, so installed copies can tell when a newer one exists.
BUILD_NUM="$(date +%Y%m%d%H%M%S)"
SHORT_VERSION="0.2.$(git rev-list --count HEAD 2>/dev/null || echo 0)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BetterFinder"

ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
swift scripts/make-icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>BetterFinder</string>
    <key>CFBundleDisplayName</key><string>BetterFinder</string>
    <key>CFBundleIdentifier</key><string>local.betterfinder.app</string>
    <key>CFBundleExecutable</key><string>BetterFinder</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$SHORT_VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUM</string>
    <key>UpdateSourcePath</key><string>$(pwd)/$APP</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppleEventsUsageDescription</key><string>BetterFinder can open your existing Finder windows as tabs.</string>
    <key>NSDesktopFolderUsageDescription</key><string>BetterFinder shows and organizes the files on your Desktop.</string>
    <key>NSDocumentsFolderUsageDescription</key><string>BetterFinder shows and organizes your Documents.</string>
    <key>NSDownloadsFolderUsageDescription</key><string>BetterFinder shows and organizes your Downloads.</string>
    <key>NSRemovableVolumesUsageDescription</key><string>BetterFinder shows files on external drives.</string>
    <key>NSNetworkVolumesUsageDescription</key><string>BetterFinder shows files on network drives.</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP" >/dev/null
echo "Built $(pwd)/$APP"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/$APP"
    cp -R "$APP" /Applications/
    echo "Installed to /Applications/$APP"
fi
