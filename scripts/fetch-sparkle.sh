#!/bin/bash
# Download the pinned Sparkle release (framework + signing tools) into a cache outside build/,
# verify its checksum, and print the directory.
set -euo pipefail
V=2.11.0
SHA=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
DIR="${SPARKLE_CACHE:-$HOME/Library/Caches/suishi-build}/sparkle-$V"
if [ ! -x "$DIR/bin/sign_update" ] || [ ! -d "$DIR/Sparkle.framework" ]; then
  rm -rf "$DIR"; mkdir -p "$DIR"
  curl -fsSL --retry 3 -o "$DIR/Sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$V/Sparkle-$V.tar.xz"
  echo "$SHA  $DIR/Sparkle.tar.xz" | shasum -a 256 -c - >/dev/null
  tar -xf "$DIR/Sparkle.tar.xz" -C "$DIR"
  rm "$DIR/Sparkle.tar.xz"
fi
echo "$DIR"
