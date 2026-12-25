# Build and test Telarmux

[Daily use](../Native/Telarmux/README.md) · [MCP](../Native/AgentMemory/README.md) · [Benchmarks](../Native/Telarmux/BENCHMARKS.md) · [Source index](../llms.txt) · [Español](telarmux-desarrollo.md)

The fork's default branch is `developer-connect`. Telarmux has its own [build script](../Native/Telarmux/build.sh) and [packager](../Native/Telarmux/package.sh). The Developer Connect installer and cmux Xcode app are separate targets.

## Prepare a trusted checkout

Use Apple Silicon with macOS 26, full Xcode and Metal, Git, Python 3, Homebrew at `/opt/homebrew`, rustup with stable Rust 1.89 or newer, and a compatible Zig version for Ghostty. Review the [repository instructions](../AGENTS.md) and [setup prerequisites](../CONTRIBUTING.md#getting-started) before running scripts.

```sh
git clone --branch developer-connect https://github.com/aldovegavergara-lang/cmux-developer-connect.git
cd cmux-developer-connect
git rev-parse HEAD
python3 scripts/verify-local.py
```

Record the commit when comparing builds. The general verifier checks the wider fork. At the time of 1.1.5, ten expired cmux flag review dates failed the policy check. Investigate any additional failures. Native app and UI tests run separately.

```sh
export CMUX_DEV_BACKEND_MODE=local
brew install libevent ncurses
rustup toolchain install stable
./scripts/setup.sh
test -f GhosttyKit.xcframework/macos-arm64_x86_64/ghostty-internal.a
test -f ghostty/LICENSE
```

Setup initializes submodules and prepares GhosttyKit. The [tmux build](../Native/Telarmux/tools/tmux.sh) checks archive hashes, applies a status-event patch and links private dependencies statically. The app requires macOS 26 even though Swift uses a 14.0 deployment target.

## Build a local copy

Use one shell for these steps. The absolute output directory must be fresh for each build with the same tag.

```sh
OUT="$(mktemp -d)"
export CARGO_TARGET_DIR="$OUT/target" MACOSX_DEPLOYMENT_TARGET=14.0
CMUX_TAG=local Native/Telarmux/build.sh "$OUT"
APP="$OUT/local/Telarmux.app"
BIN="$APP/Contents/MacOS/telar"
codesign --verify --deep --strict "$APP"
"$APP/Contents/MacOS/tmux" -V
du -sh "$APP"
```

Expect tmux 3.8a and a valid local signature. **Isolation matters.** The tag selects the bundle identifier and tmux server. HOME controls persistent layout and SQLite paths. Two tags with the same home can still share data. Avoid opening another local-profile build beside your daily installation.

## Run focused tests

```sh
python3 Native/Telarmux/check_guide.py
cargo +stable test --manifest-path Native/AgentMemory/Cargo.toml --locked --release
python3 Native/AgentMemory/tests/kanban_queue.py "$BIN"
python3 Native/AgentMemory/tests/collaboration.py "$BIN" --mixed
python3 Native/Telarmux/alerts.py "$APP/Contents/MacOS"
```

Look for executed integration tests, FIFO and cancellation coverage, unrelated peers remaining idle, and OSC status checks. For UI work use a graphical session and a unique test tag. The [test runner](../Native/Telarmux/bench.py) expects an instrumented build and supplies a temporary home and a private server.

```sh
CMUX_TAG=telarcheck-doc CHECK=1 Native/Telarmux/build.sh "$OUT"
QA="$OUT/telarcheck-doc/Telarmux.app"
python3 Native/Telarmux/bench.py "$QA" --experience --english
python3 Native/Telarmux/bench.py "$QA" --experience
python3 Native/Telarmux/bench.py "$QA" --recovery --english
python3 Native/Telarmux/bench.py "$QA"
```

Run one scenario at a time. Experience tests check actual control frames, hover, search, editing and focus. The default test language is Spanish. Recovery exercises both mouse and keyboard paths, stale alerts and private server loss. Additional scenarios include `--activity`, `--board`, `--inbox` and `--strip`. Use [restart.py](../Native/Telarmux/restart.py) for restart coverage. The [peer test](../Native/Telarmux/peers.py) uses a real Codex CLI with a loopback test provider. The [connector test](../Native/Telarmux/activity_hooks.py) needs Bun for OpenCode.

## Architecture

```mermaid
flowchart LR
    W["SwiftUI and AppKit"] --> G["GhosttyKit"]
    G <--> T["Private tmux server"]
    T <--> P["Shell or CLI"]
    W --> L["Layout and appearance"]
    W --> R["telar · Rust"]
    P -->|MCP stdio| R
    R <--> D["SQLite and FTS5"]
    P -->|Status events| T
    T -->|Pane state| W
    W --> N["macOS notifications"]
```

[Workspace.swift](../Native/Telarmux/Workspace.swift) owns layout, tmux recovery and terminal search. [UI.swift](../Native/Telarmux/UI.swift) renders the unified row. [main.swift](../Native/Telarmux/main.swift) sets window style, menu actions and the session strip. Keep activity and storage work off the typing path. Terminal search reads live tmux data. FTS5 indexes explicit memory notes.

[board.rs](../Native/AgentMemory/src/board.rs) handles identities and peer requests. [kanban.rs](../Native/AgentMemory/src/kanban.rs) manages queued cards. The [memory store](../Native/AgentMemory/src/store.rs) scopes revisions and grants. Use [llms.txt](../llms.txt) for direct links by task.

## Package a verified build

Update the marketing and build versions in the build script, the guide and the gallery version text. Keep sample data synthetic. Test the actual release executable before packaging. The packager derives the filename from the app version, rejects instrumented copies and checks for local files and build paths. Verify the release tree and the final mounted volume separately. Review screenshots and release notes for private data before publishing.

```sh
CMUX_TAG=local Native/Telarmux/package.sh "$OUT" "$OUT/delivery"
python3 Native/Telarmux/check_guide.py "$OUT/delivery"
(cd "$OUT/delivery" && shasum -a 256 -c Telarmux-1.1.6-arm64.dmg.sha256)
```

Mount the image read-only, verify the app signature, run the guide checker against the mounted volume and open the offline tour. The delivery carries one English screenshot set. The Spanish material stays in the repository. Keep test profiles, personal data, credentials and transcripts out of commits and packages.
