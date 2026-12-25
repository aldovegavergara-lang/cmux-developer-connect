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
# Never mutate a signed bundle in place or carry stale libraries into a release.
if [[ -e "$app" || -L "$app" ]]; then
    echo "Use a fresh tag or output directory" >&2
    exit 2
fi
B="$app/Contents/MacOS"
R="$app/Contents/Resources"
mkdir -p "$B" "$R/Notices"
# Rust embeds source paths in panic locations, even in stripped dependencies.
# Cargo's encoded separator also works with spaces in checkout paths.
flags=${RUSTFLAGS:-}
flags=${CARGO_ENCODED_RUSTFLAGS:-${flags// /$'\x1f'}}
for prefix in "$HOME" "${CARGO_HOME:-$HOME/.cargo}" "$(cd ../AgentMemory && pwd -P)" "$out" "$(cd "$out" && pwd -P)"; do
  flags="${flags:+$flags$'\x1f'}--remap-path-prefix=$prefix=/build"
done
CARGO_ENCODED_RUSTFLAGS="$flags" cargo +stable build --manifest-path ../AgentMemory/Cargo.toml --release --locked
cp "$out/target/release/cmux-memory" "$B/telar"
bash tools/tmux.sh "$out/deps" "$B/tmux" "$R/Notices"
for p in libevent/LICENSE ncurses/COPYING;do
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
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleVersion</key><string>25</string>
<key>CFBundleShortVersionString</key><string>1.1.6</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>Profile</key><string>$tag</string>
</dict></plist>
PLIST
opts=(-Osize -whole-module-optimization)
if [[ "${CHECK:-0}" = 1 ]];then opts=(-Osize -whole-module-optimization -D CHECK);fi
swiftc -swift-version 6 -target arm64-apple-macos14.0 "${opts[@]}" -I "$G/Headers" *.swift "$G/ghostty-internal.a" -lc++ -framework Metal -framework QuartzCore -framework Carbon -Xlinker -dead_strip -o "$B/Telarmux"
strip -x "$B/Telarmux"
for exe in "$B/tmux" "$B/telar" "$app";do codesign --force --options runtime --sign - "$exe" 2>/dev/null;done
codesign --verify --deep --strict "$app"
python3 tools/check-release.py "$app"
"$B/tmux" -V
du -sh "$app"
