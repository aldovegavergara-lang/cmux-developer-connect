#!/bin/bash
# Build only the native Apple Silicon library, without the standalone app.
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
source "$tools/archive.sh"
rev=83fb95624b0439ee660c2679b43b38c8b63769cd
sha=7759929eadaddf602d6fd5ad6b3403d854b91b7083975cd984bb525bc8275187
if [[ $(uname -m) != arm64 || $(uname -s) != Darwin || $(zig version) != 0.17.0 ]]; then
    echo 'GhosttyKit requires an Apple Silicon Mac and Zig 0.17.0 on PATH.' >&2
    exit 1
fi
mkdir -p "$1"
cd "$1"
key=$( { cat "$tools/ghostty.sh" "$tools/ghostty.patch"; xcrun --sdk macosx --show-sdk-build-version; } | shasum -a 256 | cut -d' ' -f1)
kit="$PWD/kit-$key"
if [[ ! -d "$kit" ]]; then
    file="ghostty-$rev.tar.gz"
    source_archive "$file" "https://codeload.github.com/ghostty-org/ghostty/tar.gz/$rev" "$sha" >&2
    source_archive onig-6.9.10.tar.gz https://github.com/kkos/oniguruma/releases/download/v6.9.10/onig-6.9.10.tar.gz 2a5cfc5ae259e4e97f86b68dfffc152cdaffe94e2060b770cb827238d769fc05 >&2
    source_archive simdutf-9.6.0.zip https://github.com/simdutf/simdutf/releases/download/v9.6.0/singleheader.zip 80f15da5e637e1adf215a06771708eefed34924da2df1928b9d121d72e7b01ba >&2
    work=$(mktemp -d "$PWD/kit.XXXXXXXX")
    trap 'rm -rf "$work"' EXIT
    tar -xzf "$file" -C "$work"
    mkdir "$work/ghostty-$rev/pkg/oniguruma/source"
    tar -xzf onig-6.9.10.tar.gz --strip-components 1 -C "$work/ghostty-$rev/pkg/oniguruma/source"
    unzip -oq simdutf-9.6.0.zip simdutf.cpp simdutf.h simdutf_c.h -d "$work/ghostty-$rev/pkg/simdutf/vendor"
    grep -q '^#define SIMDUTF_VERSION "9\.6\.0"' "$work/ghostty-$rev/pkg/simdutf/vendor/simdutf.h"
    cd "$work/ghostty-$rev"
    patch -s -F 0 -p0 < "$tools/ghostty.patch"
    zig build -j5 -Demit-macos-app=false -Demit-xcframework=true -Dxcframework-target=native \
        -Doptimize=ReleaseSmall -Dsentry=false -Di18n=false -Dfont-backend=coretext -Dversion-string=1.4.0+telarmux >&2
    slice=macos/GhosttyKit.xcframework/macos-arm64
    mkdir "$work/kit"
    cp -R "$slice/Headers" "$slice/libghostty-internal.a" LICENSE "$work/kit/"
    mv "$work/kit" "$kit"
fi
python3 "$tools/check-engine.py" "$kit" >&2
printf '%s\n' "$kit"
