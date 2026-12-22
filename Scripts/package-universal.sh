#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
bash Scripts/prepare.sh
build="$PWD/.build/v130"
app="$build/image/LinkPort.app"
out="$app/Contents"
mkdir -p "$out/MacOS" "$out/Resources" "$build/release"
for cpu in arm64 x86_64; do
  xcrun --sdk macosx swiftc -target "$cpu-apple-macosx13.0" -parse-as-library -O Sources/*.swift -o "$build/LinkPort-$cpu"
done
(
 cd .build/upstream/github.com/iyear/tdl@v0.20.4
 export GOWORK=off CGO_ENABLED=0
 for cpu in arm64 amd64; do
  GOARCH=$cpu go build -mod=readonly -trimpath -buildvcs=false -ldflags="-s -w" -o "$build/engine-$cpu" .
  GOARCH=$cpu go list -deps -f '{{if .Module}}{{.Module.Dir}}{{end}}' . > "$build/deps-$cpu"
 done
 cat "$(go env GOROOT)/LICENSE" > "$out/Resources/ThirdPartyNotices.txt"
 sort -u "$build/deps-arm64" "$build/deps-amd64" | while read -r mod; do
  echo; basename "$mod"
  find "$mod" -maxdepth 1 -type f \( -iname 'licen*' -o -iname 'copying*' -o -iname 'notice*' -o -iname 'copyright*' \) -exec cat {} \;
 done >> "$out/Resources/ThirdPartyNotices.txt"
)
cp -R Resources/*.lproj "$out/Resources/"
cp Resources/Info.plist "$out/"
cp Resources/AppIcon.icns LICENSE NOTICE.md "$out/Resources/"
lipo -create "$build/LinkPort-arm64" "$build/LinkPort-x86_64" -output "$out/MacOS/LinkPort"
lipo -create "$build/engine-arm64" "$build/engine-amd64" -output "$out/MacOS/engine"
if [[ ! -L "$build/image/Applications" ]]; then ln -s /Applications "$build/image/Applications"; fi
codesign -f -s - "$out/MacOS/engine"
codesign -f -s - "$app"
codesign --verify --strict --deep --all-architectures "$app"
file="$build/release/LinkPort-1.3.0-macOS-universal.dmg"
hdiutil create -volname "LinkPort 1.3.0" -srcfolder "$build/image" -fs HFS+ -format UDZO -imagekey zlib-level=9 "$file"
hdiutil verify "$file"
