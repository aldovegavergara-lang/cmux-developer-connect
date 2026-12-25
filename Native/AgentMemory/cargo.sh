#!/bin/bash
# Build only the SQLite features Telarmux needs. Do not fall back to the
# platform SQLite or to the older amalgamation in libsqlite3-sys.
set -euo pipefail
cd "$(dirname "$0")"
source ../Telarmux/tools/archive.sh
export MACOSX_DEPLOYMENT_TARGET=14.0
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$PWD/target"}
mkdir -p "$CARGO_TARGET_DIR"
CARGO_TARGET_DIR=$(cd "$CARGO_TARGET_DIR" && pwd -P)
rev=534d945ddbd5f51d67d070be11fae55804546566
digest=9433c9f33b3cce64f3cdac7c7ab41c8507492d9907e0f0d8de0c33aaa95207ef
key=$(shasum -a 256 cargo.sh | cut -d' ' -f1)
export SQLITE3_LIB_DIR="$CARGO_TARGET_DIR/sqlite-$key"
export SQLITE3_STATIC=1 SQLITE3_NO_PKG_CONFIG=1
if [[ ! -f "$SQLITE3_LIB_DIR/libsqlite3.a" ]]; then
  (
    cd "$CARGO_TARGET_DIR"
    file="sqlite-$rev.tar.gz"
    source_archive "$file" "https://codeload.github.com/sqlite/sqlite/tar.gz/$rev" "$digest"
    work=$(mktemp -d "$PWD/engine.XXXXXXXX")
    trap 'rm -rf "$work"' EXIT
    tar -xzf "$file" --strip-components 1 -C "$work"
    cd "$work"
    ./configure --disable-shared --disable-tcl --disable-readline >configure.log
    make -j4 sqlite3.c >compile.log
    clang -Os -DSQLITE_CORE -DSQLITE_THREADSAFE=1 -DSQLITE_ENABLE_FTS5 \
      -DSQLITE_DEFAULT_FOREIGN_KEYS=1 -DSQLITE_ENABLE_API_ARMOR -DSQLITE_OMIT_LOAD_EXTENSION \
      -DSQLITE_DQS=0 -DSQLITE_TRUSTED_SCHEMA=0 -c sqlite3.c -o sqlite3.o
    ar rcs libsqlite3.a sqlite3.o
    mkdir -p "$SQLITE3_LIB_DIR"
    mv libsqlite3.a "$SQLITE3_LIB_DIR/"
  )
fi
command=${1:?Specify build or test}
shift
exec cargo +stable "$command" --release --locked "$@"
