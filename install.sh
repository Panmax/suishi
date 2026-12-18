#!/bin/bash
# Build, copy to ~/Applications and (re)launch.
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
osascript -e 'tell application id "app.suishi.calendar" to quit' 2>/dev/null || true   # graceful: flushes notes
sleep 1; pkill -x Suishi 2>/dev/null || true
mkdir -p ~/Applications
rm -rf ~/Applications/岁时.app
# move, not copy: a second 岁时.app left in build/ shows up in Spotlight and Launchpad as a duplicate
mv "build/岁时.app" ~/Applications/
open ~/Applications/岁时.app
echo "installed ~/Applications/岁时.app"
