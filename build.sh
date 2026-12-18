#!/bin/bash
# Build 岁时.app with the Command Line Tools (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")"
APP="build/岁时.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
SDK="$(xcrun --show-sdk-path)"
ARCHS=${ARCHS:-$(uname -m)}          # ARCHS="arm64 x86_64" → universal binary
SPARKLE="$(./scripts/fetch-sparkle.sh)"   # pinned Sparkle (app updates), cached outside build/
BINS=()
for a in $ARCHS; do
  swiftc -O -swift-version 5 -target "$a-apple-macos14.0" -sdk "$SDK" -F "$SPARKLE" -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks Sources/*.swift -o "build/Suishi-$a"
  BINS+=("build/Suishi-$a")
done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/Suishi"
cp Info.plist "$APP/Contents/"
mkdir -p "$APP/Contents/Frameworks"
ditto "$SPARKLE/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
if [ -n "${VERSION:-}" ]; then
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
  plutil -replace CFBundleVersion -string "${BUILD_NUMBER:-1}" "$APP/Contents/Info.plist"
fi
cp Resources/lunar.min.js Resources/shim.js Resources/lunar-javascript-LICENSE.txt data/holidays.json "$APP/Contents/Resources/"
ICONSET=build/AppIcon.iconset; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$APP"
echo "built $APP ($(lipo -archs "$APP/Contents/MacOS/Suishi"))"
