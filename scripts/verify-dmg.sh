#!/bin/bash
# Check the packaged copy, since image metadata can change after signing.
set -euo pipefail
IMAGE="${1:?usage: verify-dmg.sh <image.dmg>}"
hdiutil verify "$IMAGE"
MNT=$(mktemp -d)
hdiutil attach -nobrowse -readonly -mountpoint "$MNT" "$IMAGE" >/dev/null
trap 'hdiutil detach "$MNT" >/dev/null' EXIT
APP="$MNT/岁时.app"
test -d "$APP"
test -L "$MNT/应用程序"
test -f "$MNT/.DS_Store"
codesign --verify --strict --deep "$APP"
"$(dirname "$0")/run-isolated.sh" "$APP" --selftest-sync
