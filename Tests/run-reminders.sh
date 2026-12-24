#!/bin/bash
# Builds an isolated test host. It never launches the app delegate or requests notification permission.
set -euo pipefail
cd "$(dirname "$0")/.."
DIR=$(mktemp -d -t suishi-reminders)
APP="$DIR/Test.app/Contents"
mkdir -p "$APP/MacOS" "$APP/Resources"
cp Info.plist "$APP/"
plutil -replace CFBundleIdentifier -string "local.tests.suishi.offline" "$APP/Info.plist"
cp Resources/lunar.min.js Resources/shim.js data/holidays.json "$APP/Resources/"
SPARKLE="$(./scripts/fetch-sparkle.sh)"
swiftc -swift-version 5 -DREMINDER_TESTS -target "$(uname -m)-apple-macos14.0" -F "$SPARKLE" -framework Sparkle \
  -Xlinker -rpath -Xlinker "$SPARKLE" Sources/*.swift Tests/ReminderTests.swift Tests/AnniversaryTests.swift Tests/ChecklistTests.swift Tests/KeyboardTests.swift -o "$APP/MacOS/Suishi"
"$APP/MacOS/Suishi" "$DIR"
