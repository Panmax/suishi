#!/bin/bash
# Use a private app identity even when checking an older DMG. Never run or re-sign the original.
set -euo pipefail

# snapshots.sh sources this once for the whole batch. The temporary copy belongs to this shell.
prepare_test_app() {
  local source="$1" app plist part id=local.tests.suishi.tools
  test -x "$source/Contents/MacOS/Suishi"
  TEST_DIR=$(mktemp -d -t suishi-tools)
  readonly TEST_DIR
  trap 'rm -rf "$TEST_DIR"' EXIT
  app="$(cd "$TEST_DIR" && pwd -P)/SuishiTools.app"
  plist="$app/Contents/Info.plist"
  ditto "$source" "$app"
  for part in "$app" "$app/Contents" "$plist" "$app/Contents/MacOS" "$app/Contents/MacOS/Suishi"; do
    if [[ -L "$part" ]]; then echo "unexpected link: $part" >&2; exit 1; fi
  done
  plutil -replace CFBundleIdentifier -string "$id" "$plist"
  plutil -replace CFBundleName -string SuishiTools "$plist"
  plutil -replace CFBundleDisplayName -string SuishiTools "$plist"
  codesign --force --sign - --identifier "$id" --timestamp=none "$app"
  codesign --verify --strict --deep -R="identifier \"$id\"" "$app"
  test "$(plutil -extract CFBundleIdentifier raw "$plist")" = "$id"
  TEST_BINARY="$app/Contents/MacOS/Suishi"
}

if [[ "$BASH_SOURCE" == "$0" ]]; then
  if ! [[ ( $# -eq 2 && "$2" == --selftest-sync ) || ( $# -ge 3 && "$2" == --snapshot ) ]]; then
    echo "usage: $0 <岁时.app> --selftest-sync | --snapshot <file.png> [options]" >&2
    exit 2
  fi
  prepare_test_app "$1"
  shift
  "$TEST_BINARY" "$@"
fi
