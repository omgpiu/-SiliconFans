#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}"
VERSION="${VERSION:-0.0.0}"
APP_NAME=SiliconFans
DIST=dist
APP="$DIST/$APP_NAME.app"
WORK=.build/bundle

rm -rf "$APP" "$WORK"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$WORK"

swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)"
cp "$BIN/$APP_NAME" "$BIN/fanctl" "$APP/Contents/MacOS/"

sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp -R Resources/en.lproj Resources/ru.lproj "$APP/Contents/Resources/"

swift scripts/make-icon.swift "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign - --options runtime "$APP/Contents/MacOS/fanctl"
codesign --force --sign - --options runtime "$APP"
codesign --verify --strict "$APP"

echo "$APP ($VERSION)"

if [[ "${1:-}" == "--dmg" ]]; then
    DMG="$DIST/$APP_NAME-$VERSION.dmg"
    rm -rf "$WORK/dmg" "$DMG"
    mkdir -p "$WORK/dmg"
    cp -R "$APP" "$WORK/dmg/"
    ln -s /Applications "$WORK/dmg/Applications"
    hdiutil create -volname "$APP_NAME" -srcfolder "$WORK/dmg" -format UDZO -ov "$DMG" >/dev/null
    (cd "$DIST" && shasum -a 256 "$APP_NAME-$VERSION.dmg" | tee "$APP_NAME-$VERSION.dmg.sha256")
fi
