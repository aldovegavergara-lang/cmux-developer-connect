#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export CMUX_DEV_BACKEND_MODE=local MACOSX_DEPLOYMENT_TARGET=14.0
tag=${CMUX_TAG:?Specify an isolated tag}
[[ "$tag" =~ ^[a-z][a-z0-9-]{0,28}$ ]] || exit 2
out=${1:?Specify an absolute output directory}
[[ "$out" = /* ]] || exit 2
export CARGO_TARGET_DIR="$out/target"
G=../../GhosttyKit.xcframework/macos-arm64_x86_64
app="$out/$tag/Telarmux.app"
B="$app/Contents/MacOS"
R="$app/Contents/Resources"
F="$app/Contents/Frameworks"
mkdir -p "$B" "$F" "$R/Notices"
cargo +1.88.0 build --manifest-path ../AgentMemory/Cargo.toml --release --locked
cp "$out/target/release/cmux-memory" "$B/telar"
cp /opt/homebrew/bin/tmux "$B/tmux"
chmod u+w "$B/tmux"
for lib in /opt/homebrew/opt/{utf8proc/lib/libutf8proc.3,ncurses/lib/libncursesw.6,libevent/lib/libevent_core-2.1.7}.dylib; do
    name=$(basename "$lib")
    cp "$lib" "$F/$name"
    chmod u+w "$F/$name"
    install_name_tool -id "@loader_path/$name" "$F/$name" 2>/dev/null
    install_name_tool -change "$lib" "@executable_path/../Frameworks/$name" "$B/tmux" 2>/dev/null
done
for p in tmux/COPYING libevent/LICENSE ncurses/COPYING utf8proc/LICENSE.md;do
  cp "/opt/homebrew/opt/$p" "$R/Notices/${p%/*}.txt"
done
cp ../../ghostty/LICENSE "$R/Notices/Ghostty.txt"
cp ../../LICENSE "$R/Notices/cmux.txt"
for term in xterm-256color tmux-256color screen-256color; do
    path=$(printf %x "'$term")/$term
    mkdir -p "$R/terminfo/$(dirname "$path")"
    cp "/opt/homebrew/opt/ncurses/share/terminfo/$path" "$R/terminfo/$path"
done
cp tmux.conf "$R/"
python3 localize.py "$R"
mkdir -p "$out/Telarmux.iconset"
swiftc -parse-as-library tools/icon.swift -o "$out/icon"
"$out/icon" "$out/Telarmux.iconset"
iconutil --convert icns "$out/Telarmux.iconset" --output "$R/Telarmux.icns"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Telarmux</string>
<key>CFBundleIdentifier</key><string>cl.telarmux.$tag</string>
<key>CFBundleName</key><string>Telarmux</string>
<key>CFBundleIconFile</key><string>Telarmux</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleDevelopmentRegion</key><string>es</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>Profile</key><string>$tag</string>
</dict></plist>
PLIST
opts=(-Osize -whole-module-optimization)
if [[ "${CHECK:-0}" = 1 ]];then opts=(-Osize -whole-module-optimization -D CHECK);fi
swiftc -swift-version 6 -target arm64-apple-macos14.0 "${opts[@]}" -I "$G/Headers" *.swift "$G/ghostty-internal.a" -lc++ -framework Metal -framework QuartzCore -framework Carbon -Xlinker -dead_strip -o "$B/Telarmux"
strip -x "$B/Telarmux"
for exe in "$F/"* "$B/tmux" "$B/telar" "$app";do codesign --force --sign - "$exe" 2>/dev/null;done
codesign --verify --deep --strict "$app"
du -sh "$app"
