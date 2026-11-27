#!/usr/bin/env bash
# Compile-check both scripts with the Luau compiler (downloads it on first run).
set -e
cd "$(dirname "$0")/.."
if [ ! -x tools/bin/luau-compile ]; then
  mkdir -p tools/bin
  curl -sSL -o tools/bin/luau.zip https://github.com/luau-lang/luau/releases/download/0.650/luau-ubuntu.zip
  unzip -o -q tools/bin/luau.zip -d tools/bin && rm tools/bin/luau.zip
fi
tools/bin/luau-compile --null atlas.lua
tools/bin/luau-compile --null itemtracker.lua
echo "Both scripts compile."
