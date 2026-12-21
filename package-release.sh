#!/bin/sh
set -eu
cd "$(dirname "$0")"
case "${1:-}" in
    preview)
        unset DEVELOPER_ID
        suffix="-preview"
        ;;
    production)
        : "${DEVELOPER_ID:?Set a Developer ID Application signing identity}"
        : "${NOTARY_PROFILE:?Set your notarytool keychain profile name}"
        suffix=""
        ;;
    *) echo "Usage: sh package-release.sh preview|production" >&2; exit 2 ;;
esac
sh build-app.sh
app=".build/universal/Fluid Auto Mic.app"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
mkdir -p dist
if [ "$1" = production ]; then
    ditto -c -k --keepParent "$app" .build/submit.zip
    xcrun notarytool submit .build/submit.zip --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$app"
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose "$app"
fi
archive="Fluid-Auto-Mic-$version$suffix-universal.zip"
ditto -c -k --keepParent "$app" "dist/$archive"
cd dist
unzip -tq "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
