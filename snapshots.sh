#!/bin/bash
# Render README / self-test screenshots off-screen (does not touch your real data).
set -euo pipefail
cd "$(dirname "$0")"
B="build/岁时.app/Contents/MacOS/Suishi"
[ -x "$B" ] || ./build.sh          # install.sh moves the bundle out of build/
OUT=${1:-docs/screenshots}; mkdir -p "$OUT"
birthday=$'晚上六点半，一家人吃饭。\n- [x] 订个靠窗的位子\n- [ ] 下班去取桂花蛋糕'
$B --snapshot "$OUT/light.png" --demo-notes
$B --snapshot "$OUT/dark.png" --demo-notes --dark
$B --snapshot "$OUT/note.png" --date 2026-12-21 --color 0 --note $'明天冬至，今晚去爸妈家包饺子。\n- [x] 和妈妈确认晚饭时间\n- [ ] 买两斤肉馅和一把小葱\n- [ ] 带上给爸爸的围巾\n- [ ] 取回洗好的大衣'
$B --snapshot "$OUT/spring-festival.png" --date 2027-02-05
$B --snapshot "$OUT/range.png" --date 2026-12-28 --range 2027-01-29
$B --snapshot "$OUT/notes.png" --demo-notes --date "$(date -v+7d +%Y-%m-%d)" --note "$birthday" --color 3 --overlay notes
$B --snapshot "$OUT/settings.png" --overlay settings
$B --snapshot "$OUT/settings-themes.png" --overlay settings --palette celadon
$B --snapshot "$OUT/picker.png" --overlay picker --date 2027-03-01
$B --snapshot "$OUT/years.png" --overlay years
$B --snapshot "$OUT/weekno-dark.png" --dark --weekno --date 2026-11-28 --color 0 --note $'- [x] 给家里打电话\n- [x] 收好换季的衣服\n周末愉快！'
$B --snapshot "$OUT/leap.png" --date 2025-07-30
$B --snapshot "$OUT/large.png" --demo-notes --size 440x800 --note "$birthday" --date "$(date -v+7d +%Y-%m-%d)"
day=(--demo-anniversaries --date 2027-09-06)
$B --snapshot "$OUT/anniversary.png" "${day[@]}" --overlay anniversaryEditor
$B --snapshot "$OUT/anniversary-new.png" --overlay anniversaryEditor
$B --snapshot "$OUT/anniversary-compact.png" --overlay anniversaryEditor --demo-anniversaries --size 330x560
$B --snapshot "$OUT/anniversary-list.png" --overlay anniversaries --demo-anniversaries
$B --snapshot "$OUT/anniversary-empty.png" --overlay anniversaries
$B --snapshot "$OUT/anniversary-list-dark.png" --overlay anniversaries --demo-anniversaries --size 330x560 --dark
day+=(--note "$birthday" --color 3)
for p in xuan celadon indigo sakura ink system; do
  $B --snapshot "$OUT/theme-$p.png" "${day[@]}" --palette "$p"
  $B --snapshot "$OUT/theme-$p-dark.png" "${day[@]}" --palette "$p" --dark
done
