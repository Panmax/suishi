#!/bin/bash
# Rebuild the README / website images from docs/screenshots (run ./snapshots.sh first):
#   docs/hero.png, docs/themes.png, website/img/og.png, website/img/*.webp
# Pass --readme-only after ./build.sh to refresh the native screenshots and README without changing website/.
# Needs Google Chrome (headless rendering of packaging/*.html), cwebp (brew install webp) and Node.
set -euo pipefail
cd "$(dirname "$0")/.."
CHROME=${CHROME:-"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"}
[ -x "$CHROME" ] || { echo "Google Chrome not found (set CHROME=...)"; exit 1; }
case ${1:-} in
  --readme-only) ./snapshots.sh ;;
  "") command -v cwebp >/dev/null || { echo "cwebp not found: brew install webp"; exit 1; } ;;
  *) echo "usage: $0 [--readme-only]" >&2; exit 2 ;;
esac
[ -f docs/screenshots/light.png ] || { echo "run ./snapshots.sh first"; exit 1; }

shot() {  # shot <html?query> <width> <height> <out.png>
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=2 \
    --window-size="$2,$3" --virtual-time-budget=3000 --screenshot="$PWD/$4" "file://$PWD/$1" >/dev/null 2>&1
  [ "$(sips -g pixelWidth "$4" | awk '/pixelWidth/{print $2}')" = "$(($2 * 2))" ] || { echo "unexpected size for $4"; exit 1; }
}

# menu bar in the hero matches the day the screenshots were taken (today)
LUNAR=$(node -e "const L=require('./Resources/lunar.min.js');process.stdout.write(L.Lunar.fromDate(new Date()).getDayInChinese())")
WEEK=(日 一 二 三 四 五 六)
CLOCK="$(date +%-m月%-d日) 周${WEEK[$(date +%w)]} $(date +%H:%M)"
enc() { node -e "process.stdout.write(encodeURIComponent(process.argv[1]))" "$1"; }
shot "packaging/hero.html?d=$(date +%-d)&lunar=$(enc "$LUNAR")&clock=$(enc "$CLOCK")" 1200 680 docs/hero.png
shot "packaging/themes.html" 1125 832 docs/themes.png
shot "packaging/gatekeeper.html" 1120 400 docs/gatekeeper.png
if [ "${1:-}" = --readme-only ]; then
  echo "wrote docs/screenshots, docs/hero.png, docs/themes.png and docs/gatekeeper.png"
  exit 0
fi
sips -z 680 1200 docs/hero.png --out website/img/og.png >/dev/null

# website: every webp that has a screenshot of the same name
for w in website/img/*.webp; do
  n=$(basename "$w" .webp)
  [ -f "docs/screenshots/$n.png" ] && cwebp -quiet -q 86 "docs/screenshots/$n.png" -o "$w"
done
echo "wrote docs/hero.png docs/themes.png website/img/og.png website/img/*.webp"
