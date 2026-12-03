#!/bin/sh
# Builds build/TuxFlash.app with only the Command Line Tools (Xcode works too):
# SwiftPM release binary (universal when possible) + Info.plist + .icns icon +
# localizations, signed with the hardened runtime.
#
# Environment (all optional):
#   SIGN_IDENTITY  codesign identity, e.g. "Developer ID Application: Name (TEAMID)".
#                  Default "-" = ad-hoc signature (fine for local use).
#   VERSION        overrides MARKETING_VERSION from project.yml (CI sets it from the tag).
set -eu
cd "$(dirname "$0")/.."

VERSION=${VERSION:-$(awk '/MARKETING_VERSION:/ { print $2; exit }' project.yml)}
BUILD=$(awk '/CURRENT_PROJECT_VERSION:/ { print $2; exit }' project.yml)
SIGN_IDENTITY=${SIGN_IDENTITY:--}
APP=build/TuxFlash.app

# Universal if the toolchain can do it, otherwise the native architecture.
if swift build -c release --arch arm64 --arch x86_64 >/dev/null 2>&1; then
    BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/TuxFlash
else
    swift build -c release
    BIN=$(swift build -c release --show-bin-path)/TuxFlash
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/TuxFlash"

PLIST="$APP/Contents/Info.plist"
cp TuxFlash/Info.plist "$PLIST"
plutil -replace CFBundleExecutable -string TuxFlash "$PLIST"
plutil -replace CFBundleIdentifier -string app.tuxflash.TuxFlash "$PLIST"
plutil -replace CFBundleName -string TuxFlash "$PLIST"
plutil -replace CFBundlePackageType -string APPL "$PLIST"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$PLIST"
plutil -replace CFBundleVersion -string "$BUILD" "$PLIST"
plutil -replace LSMinimumSystemVersion -string 13.0 "$PLIST"
plutil -replace CFBundleIconFile -string AppIcon "$PLIST"

ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
cp TuxFlash/Assets.xcassets/AppIcon.appiconset/*.png "$ICONSET/"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
# Localizations (Ukrainian keys, English translation).
cp -R TuxFlash/Resources/*.lproj "$APP/Contents/Resources/"
rm -rf "$ICONSET"

if [ "$SIGN_IDENTITY" = "-" ]; then
    codesign --force --options runtime --sign - "$APP"
else
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/TuxFlash"))"
