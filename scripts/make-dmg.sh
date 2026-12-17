#!/bin/bash
# Package build/岁时.app into Suishi-<version>.dmg with the install guide background.
# Needs Python 3; dmgbuild is installed into build/.venv on first run.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="build/岁时.app"
[ -d "$APP" ] || { echo "run ./build.sh first"; exit 1; }
VERSION=${VERSION:-$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")}
OUT=${OUT:-"Suishi-$VERSION.dmg"}

if [ ! -x build/.venv/bin/dmgbuild ]; then
  python3 -m venv build/.venv
  build/.venv/bin/pip install --quiet "dmgbuild>=1.6"
fi
# Retina-aware background (1x + 2x in one TIFF)
tiffutil -cathidpicheck packaging/dmg-background.png packaging/dmg-background@2x.png -out build/dmg-background.tiff >/dev/null

rm -f "$OUT"
build/.venv/bin/dmgbuild -s packaging/dmg-settings.py \
  -D app="$APP" -D bg=build/dmg-background.tiff -D icon="$APP/Contents/Resources/AppIcon.icns" \
  "岁时 $VERSION" "$OUT"
echo "built $OUT ($(du -h "$OUT" | cut -f1))"
