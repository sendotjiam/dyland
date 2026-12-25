#!/bin/sh
# Builds the release binary and wraps it in build/Tiny Crew.app, so it can be opened like
# any app and added under System Settings > General > Login Items.
# The bundle holds three files, so a rebuild overwrites them in place.
set -eu
cd "$(dirname "$0")/.."

swift build -c release
app="build/Tiny Crew.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/TinyCrew "$app/Contents/MacOS/TinyCrew"
cp scripts/Info.plist "$app/Contents/Info.plist"
cp scripts/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
# An ad hoc signature is enough to run on this Mac.
codesign --force --sign - "$app"
echo "Built $app"
