#!/bin/bash
# Update Panmax/homebrew-tap Casks/suishi.rb to match a published GitHub Release.
# Usage: ./scripts/update-homebrew-tap.sh [version]
# Works locally via `gh` CLI (logged in as Panmax), or in CI when GH_TOKEN / HOMEBREW_TAP_TOKEN has access to Panmax/homebrew-tap.
set -euo pipefail

TAP_REPO="${TAP_REPO:-Panmax/homebrew-tap}"
APP_REPO="${APP_REPO:-Panmax/suishi}"

if [[ $# -ge 1 && -n "$1" ]]; then
  VER="${1#v}"
  TAG="v${VER}"
else
  TAG=$(gh api "repos/${APP_REPO}/releases/latest" --jq .tag_name)
  VER="${TAG#v}"
fi

SHA_FILE_URL="https://github.com/${APP_REPO}/releases/download/${TAG}/Suishi-${VER}.sha256"
DMG_SHA=$(curl -fsSL "$SHA_FILE_URL" | awk "/Suishi-${VER}\.dmg/ {print \$1}")
if ! [[ "$DMG_SHA" =~ ^[0-9a-f]{64}$ ]]; then
  echo "error: failed to read valid DMG SHA-256 from $SHA_FILE_URL (got '$DMG_SHA')" >&2
  exit 1
fi

META=$(gh api "repos/${TAP_REPO}/contents/Casks/suishi.rb")
BLOB_SHA=$(printf '%s' "$META" | python3 -c 'import sys,json; print(json.load(sys.stdin)["sha"])')
CURRENT=$(printf '%s' "$META" | python3 -c 'import sys,json,base64; print(base64.b64decode(json.load(sys.stdin)["content"]).decode("utf-8"))')

UPDATED=$(python3 - "$VER" "$DMG_SHA" "$CURRENT" <<'PY'
import re, sys
ver, sha, cur = sys.argv[1], sys.argv[2], sys.argv[3]
out = re.sub(r'version\s+"[^"]+"', f'version "{ver}"', cur, count=1)
out = re.sub(r'sha256\s+"[0-9a-f]{64}"', f'sha256 "{sha}"', out, count=1)
sys.stdout.write(out)
PY
)

if [[ "$UPDATED" == "$CURRENT" ]]; then
  echo "${TAP_REPO} Casks/suishi.rb is already at ${VER} (${DMG_SHA})"
  exit 0
fi

B64=$(printf '%s' "$UPDATED" | base64 | tr -d '\n')
gh api --method PUT "repos/${TAP_REPO}/contents/Casks/suishi.rb" \
  -f message="suishi ${VER}" \
  -f content="$B64" \
  -f sha="$BLOB_SHA" >/dev/null

echo "Updated ${TAP_REPO} Casks/suishi.rb -> ${VER} (${DMG_SHA})"
