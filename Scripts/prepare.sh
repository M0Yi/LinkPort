#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
zip=.build/tdl-v0.20.4.zip
if [[ ! -f "$zip" ]]; then
  curl --fail --location --retry 3 --proto '=https' \
    'https://proxy.golang.org/github.com/iyear/tdl/@v/v0.20.4.zip' -o "$zip.tmp"
  mv "$zip.tmp" "$zip"
fi
echo "5c59a9d976bd7b5a0f7e3ca4152a56799f149536a279ae38801b87b3f33cedfc  $zip" | shasum -a 256 -c -
mkdir -p .build/upstream
unzip -qo "$zip" -d .build/upstream
root=.build/upstream/github.com/iyear/tdl@v0.20.4
cp -R Engine/. "$root/"
