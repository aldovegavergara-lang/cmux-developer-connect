#!/bin/bash
# Package an already verified local build without copying test files or user data.
set -euo pipefail
cd "$(dirname "$0")"
out=$1
app="$out/${CMUX_TAG:?Specify a build tag}/Telarmux.app"
dest=$2
[[ "$out" = /* && "$dest" = /* && -d "$app" ]]
codesign --verify --strict --deep "$app"
if LC_ALL=C grep -aq 'CHECK SAMPLE' "$app/Contents/MacOS/Telarmux"; then exit 2; fi
[[ "$CMUX_TAG" != telarcheck* ]]
stage=$(mktemp -d "$out/pack.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$dest"
ditto "$app" "$stage/Telarmux.app"
ln -s /Applications "$stage/Applications"
for folder in "$stage" "$dest"; do
  cp README.md "$folder/Guia.md"
  sed 's|(README.md)|(Guia.md)|g' REFERENCIA.md > "$folder/REFERENCIA.md"
  cp SEGURIDAD.md "$folder/"
  sed 's@(README.md)@(Guia.md)@g' MEDICIONES.md > "$folder/MEDICIONES.md"
  mkdir -p "$folder/guia" "$folder/tools/opencode"
  cp guia/*.png guia/index.html "$folder/guia/"
  cp tools/opencode/tui.ts "$folder/tools/opencode/"
  cp tools/subagents.json tools/connect-activity.py "$folder/tools/"
done
name=Telarmux-1.1.3-arm64.dmg
hdiutil create -quiet -volname Telarmux -fs HFS+ -srcfolder "$stage" -format UDZO "$dest/$name"
hdiutil verify "$dest/$name" | tail -1
cd "$dest"
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
