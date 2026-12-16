#!/bin/bash
# Builds build/LyricsWidget.app for Apple silicon and Intel. Needs only the Xcode Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

APP="build/LyricsWidget.app"
BINARIES=()
for ARCH in arm64 x86_64; do
    swift build -c release --triple "$ARCH-apple-macosx14.0"
    BINARIES+=(".build/$ARCH-apple-macosx/release/LyricsWidget")
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/LyricsWidget"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
echo "Built $APP"
