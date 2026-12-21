#!/bin/sh
set -eu
cd "$(dirname "$0")"
for arch in arm64 x86_64; do
    swift build -c release --product FluidAutoMic --triple "$arch-apple-macosx" \
        -Xswiftc -gnone
done
app=".build/universal/Fluid Auto Mic.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
binary="$app/Contents/MacOS/FluidAutoMic"
lipo -create .build/arm64-apple-macosx/release/FluidAutoMic \
    .build/x86_64-apple-macosx/release/FluidAutoMic -output "$binary"
lipo "$binary" -verify_arch arm64 x86_64
strip -S -no_code_signature_warning "$binary"
if [ -n "${DEVELOPER_ID:-}" ]; then
    codesign --force --sign "$DEVELOPER_ID" --options runtime --timestamp \
        --entitlements Audio.entitlements "$app"
else
    echo "Preview only: ad-hoc signing without notarization."
    codesign --force --sign - "$app"
fi
codesign --verify --strict "$app"
echo "Built $app"
