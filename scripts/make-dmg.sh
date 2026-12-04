#!/bin/sh
# Packages build/TuxFlash.app for distribution:
#   build/TuxFlash-<version>.dmg  — drag-to-Applications disk image
#   build/TuxFlash-<version>.zip  — the plain app, zipped
# Builds the app first when it is missing (or with --rebuild).
#
# Environment (all optional):
#   SIGN_IDENTITY   see build-app.sh; with a Developer ID the DMG is signed too.
#   NOTARY_PROFILE  `xcrun notarytool store-credentials` profile name: the DMG is
#                   notarized and stapled (needs a Developer ID SIGN_IDENTITY).
#   VERSION         see build-app.sh.
set -eu
cd "$(dirname "$0")/.."

APP=build/TuxFlash.app
if [ ! -d "$APP" ] || [ "${1:-}" = "--rebuild" ]; then
    ./scripts/build-app.sh
fi

VERSION=${VERSION:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")}
DMG=build/TuxFlash-$VERSION.dmg
ZIP=build/TuxFlash-$VERSION.zip
SIGN_IDENTITY=${SIGN_IDENTITY:--}

# Disk image: the app next to a link to /Applications.
STAGING=build/dmg-staging
rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
ditto "$APP" "$STAGING/TuxFlash.app"
ln -s /Applications "$STAGING/Applications"
# hdiutil now and then fails with "Resource busy" (notably on CI runners): retry.
attempt=1
until hdiutil create -quiet -volname "TuxFlash $VERSION" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG"; do
    [ "$attempt" -ge 5 ] && { echo "error: hdiutil create failed $attempt times" >&2; exit 1; }
    attempt=$((attempt + 1))
    sleep 3
done
rm -rf "$STAGING"

if [ "$SIGN_IDENTITY" != "-" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
    if [ -n "${NOTARY_PROFILE:-}" ]; then
        xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DMG"
    fi
fi
hdiutil verify -quiet "$DMG"

# Zip: ditto keeps the signature and extended attributes intact.
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

shasum -a 256 "$DMG" "$ZIP" | sed 's#build/##' > build/SHA256SUMS.txt
echo "Built $DMG and $ZIP"
cat build/SHA256SUMS.txt
