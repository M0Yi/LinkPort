#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
bash Scripts/prepare.sh
out="$PWD/.build/LinkPort.app/Contents"
mkdir -p "$out/MacOS" "$out/Resources"
(
  cd .build/upstream/github.com/iyear/tdl@v0.20.4
  GOWORK=off go build -mod=readonly -trimpath -buildvcs=false -ldflags="-s -w" -o "$out/MacOS/engine" .
)
xcrun swiftc -parse-as-library -O Sources/*.swift -o "$out/MacOS/LinkPort"
cp -R Resources/*.lproj "$out/Resources/"
cp Resources/Info.plist "$out/"
cp Resources/AppIcon.icns LICENSE NOTICE.md "$out/Resources/"
plutil -lint "$out/Info.plist"
codesign --force --sign - "$out/MacOS/engine"
codesign --force --sign - .build/LinkPort.app
codesign --verify --deep --strict .build/LinkPort.app
echo 'Built .build/LinkPort.app'
