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
python3 tools/check-release.py "$app" "$CMUX_TAG"
stage=$(mktemp -d "$out/pack.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$dest"
ditto --noextattr --norsrc --noacl "$app" "$stage/Telarmux.app"
ln -s /Applications "$stage/Applications"
for folder in "$stage" "$dest"; do
  # Keep a single offline image set. The Spanish archive stays available in Git.
  archive=https://github.com/aldovegavergara-lang/telarmux/blob/main/Native/Telarmux
  for doc in README.md REFERENCE.md SECURITY.md BENCHMARKS.md; do
    sed -E "s@\]\((README.es|REFERENCIA|SEGURIDAD|MEDICIONES)\.md\)@]($archive/\1.md)@g" "$doc" > "$folder/$doc"
  done
  mkdir -p "$folder/guide" "$folder/tools/opencode"
  cp -X guide/*.png guide/index.html "$folder/guide/"
  cp -X tools/opencode/tui.ts "$folder/tools/opencode/"
  cp -X tools/subagents.json tools/connect-activity.py "$folder/tools/"
done
python3 tools/package-notices.py "$stage/THIRD_PARTY_NOTICES.txt"
cp -X "$stage/THIRD_PARTY_NOTICES.txt" "$dest/"
python3 check_guide.py "$stage"
python3 tools/check-release.py "$stage"
codesign --verify --strict --deep "$stage/Telarmux.app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
name="Telarmux-$version-arm64.dmg"
hdiutil create -quiet -volname Telarmux -fs HFS+ -srcfolder "$stage" -format UDZO "$dest/$name"
hdiutil verify "$dest/$name" | tail -1
cd "$dest"
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
