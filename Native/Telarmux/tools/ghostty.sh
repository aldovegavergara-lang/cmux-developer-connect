#!/bin/bash
# Build only the native Apple Silicon library, without the standalone app.
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
source "$tools/archive.sh"
rev=a53c76d06b14c84b4ff5e159b02835ed167901e8
sha=d9582e668405158e42e392f59941b82f5e4174f3e51ce94764db125fe61881af
if [[ $(uname -m) != arm64 || $(uname -s) != Darwin || $(zig version) != 0.16.0 ]]; then
    echo 'GhosttyKit requires an Apple Silicon Mac and Zig 0.16.0 on PATH.' >&2
    exit 1
fi
mkdir -p "$1"
cd "$1"
key=$( { cat "$tools/ghostty.sh"; xcrun --sdk macosx --show-sdk-build-version; } | shasum -a 256 | cut -d' ' -f1)
kit="$PWD/kit-$key"
if [[ ! -d "$kit" ]]; then
    file="ghostty-$rev.tar.gz"
    source_archive "$file" "https://codeload.github.com/manaflow-ai/ghostty/tar.gz/$rev" "$sha" >&2
    work=$(mktemp -d "$PWD/kit.XXXXXXXX")
    trap 'rm -rf "$work"' EXIT
    tar -xzf "$file" -C "$work"
    cd "$work/ghostty-$rev"
    zig build -j5 -Demit-macos-app=false -Demit-xcframework=true -Dxcframework-target=native \
        -Doptimize=ReleaseSmall -Dsentry=false -Di18n=false -Dversion-string=1.3.2-dev+a53c76d >&2
    slice=macos/GhosttyKit.xcframework/macos-arm64
    mkdir "$work/kit"
    cp -R "$slice/Headers" "$slice/libghostty-internal.a" LICENSE "$work/kit/"
    mv "$work/kit" "$kit"
fi
printf '%s\n' "$kit"
