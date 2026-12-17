#!/bin/bash
# Build, copy to ~/Applications and (re)launch.
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
pkill -x Suishi 2>/dev/null || true
mkdir -p ~/Applications
rm -rf ~/Applications/岁时.app
cp -R "build/岁时.app" ~/Applications/
open ~/Applications/岁时.app
echo "installed ~/Applications/岁时.app"
