#!/bin/bash
# Link private dependencies statically so local Hardened Runtime builds can
# retain library validation without needing a Developer ID entitlement.
set -euo pipefail
tools=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"
cd "$1"
source_archive() {
    local file=$1 url=$2 digest=$3
    if [[ ! -f "$file" ]]; then
        curl --proto '=https' --proto-redir '=https' --retry 2 -fsSL "$url" -o "$file.tmp"
        mv "$file.tmp" "$file"
    fi
    echo "$digest  $file" | shasum -a 256 -c -
}
source_archive tmux-3.8a.tar.gz https://github.com/tmux/tmux/releases/download/3.8a/tmux-3.8a.tar.gz fabf29af2d69e2760f3d07aed912f281907290a25ec4459e31e4b8cff154d0c9
source_archive utf8proc-2.11.3.tar.gz https://github.com/JuliaStrings/utf8proc/archive/refs/tags/v2.11.3.tar.gz abfed50b6d4da51345713661370290f4f4747263ee73dc90356299dfc7990c78
work=$(mktemp -d "$PWD/build.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
tar -xzf tmux-3.8a.tar.gz -C "$work"
tar -xzf utf8proc-2.11.3.tar.gz -C "$work"
cd "$work/tmux-3.8a"
cp "$tools/telar-notify.h" .
patch -s -F 0 -p0 < "$tools/tmux-notify.patch"
export MACOSX_DEPLOYMENT_TARGET=26.0
export CFLAGS="-Os -fstack-protector-strong -ffile-prefix-map=$work=."
export LDFLAGS="-Wl,-dead_strip"
export LIBEVENT_CORE_CFLAGS="-I/opt/homebrew/opt/libevent/include"
export LIBEVENT_CORE_LIBS=/opt/homebrew/opt/libevent/lib/libevent_core.a
export LIBTINFOW_CFLAGS="-I/opt/homebrew/opt/ncurses/include"
export LIBTINFOW_LIBS=/opt/homebrew/opt/ncurses/lib/libncursesw.a
export LIBUTF8PROC_CFLAGS="-I../utf8proc-2.11.3"
export LIBUTF8PROC_LIBS="../utf8proc-2.11.3/utf8proc.o"
clang -Os -c ../utf8proc-2.11.3/utf8proc.c -o "$LIBUTF8PROC_LIBS"
./configure --disable-jemalloc --enable-utf8proc --enable-sixel --with-TERM=tmux-256color >configure.log
make -j4 >compile.log
strip -x tmux
otool -L tmux
if otool -L tmux | tail -n +2 | grep -vE '^[[:space:]]+/(usr/lib|System/Library)/'; then exit 1; fi
cp tmux "$2"
cp COPYING "$3/tmux.txt"
cp ../utf8proc-2.11.3/LICENSE.md "$3/utf8proc.txt"
