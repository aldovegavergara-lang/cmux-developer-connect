# Build and test Telarmux

[Daily use](../Native/Telarmux/README.md) · [MCP](../Native/AgentMemory/README.md) · [Benchmarks](../Native/Telarmux/BENCHMARKS.md) · [Source index](../llms.txt) · [Español](telarmux-desarrollo.md)

The [build script](../Native/Telarmux/build.sh) and [packager](../Native/Telarmux/package.sh) run independently of the former cmux targets. The default branch of `aldovegavergara-lang/telarmux` is `main`. The 1.1.6 tag predates this split.

## Prepare a trusted checkout

Use Apple Silicon with macOS 26, full Xcode and Metal, Git, Python 3, Homebrew at `/opt/homebrew`, rustup with stable Rust 1.89 or newer, and [Zig 0.17.0](https://ziglang.org/download/). Put that Zig version on PATH. Review the [repository instructions](../AGENTS.md) before running scripts.

```sh
git clone --depth 1 https://github.com/aldovegavergara-lang/telarmux.git telarmux
cd telarmux
git rev-parse HEAD
python3 scripts/verify-local.py
brew install libevent ncurses
rustup toolchain install stable
zig version
```

The offline checks cover scripts, guide links, localization and package safeguards. They do not compile or launch the app.

The first build fetches [pinned Ghostty sources](../Native/Telarmux/tools/ghostty.sh), verifies SHA-256 and builds only the native Apple Silicon library with Zig’s `ReleaseSmall` profile. A small local patch adds the grid and keyboard APIs to upstream Ghostty 1.4.0. Use the [dependency inventory](dependencies.md) to review pinned versions. The Rust helper builds the reviewed SQLite snapshot with Make, Clang and Tcl. Use `cargo.sh` for every build and test so Cargo links this exact static library. Crash reporting is disabled at compile time. The build keeps the headers, static library and license in the output directory for later tags. Removing that directory clears this build cache. No Git submodules, prebuilt framework, cmux server or account are needed.

The [tmux build](../Native/Telarmux/tools/tmux.sh) checks archive hashes, applies a status-event patch and links private dependencies statically. The app requires macOS 26 even though Swift uses a 14.0 deployment target. The `CMUX_TAG` environment variable remains compatible with existing build commands.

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
Native/AgentMemory/cargo.sh test
python3 Native/AgentMemory/tests/kanban_queue.py "$BIN"
python3 Native/AgentMemory/tests/automations.py "$BIN"
python3 Native/AgentMemory/tests/collaboration.py "$BIN" --mixed
python3 Native/Telarmux/alerts.py "$APP/Contents/MacOS"
```

Look for executed integration tests, FIFO and cancellation coverage, unrelated peers remaining idle, and OSC status checks. For UI work use a graphical session and a unique test tag. The [test runner](../Native/Telarmux/bench.py) expects an instrumented build and supplies a temporary home and a private server.

```sh
CMUX_TAG=telarcheck-doc CHECK=1 Native/Telarmux/build.sh "$OUT"
QA="$OUT/telarcheck-doc/Telarmux.app"
python3 Native/Telarmux/recovery.py "$QA"
python3 Native/Telarmux/recovery.py "$QA" --burst
python3 Native/Telarmux/bench.py "$QA" --automations --english
python3 Native/Telarmux/bench.py "$QA" --experience --english
python3 Native/Telarmux/bench.py "$QA" --experience
python3 Native/Telarmux/bench.py "$QA" --recovery --english
python3 Native/Telarmux/bench.py "$QA"
```

Run one scenario at a time. Experience tests check actual control frames, hover, search, editing and focus. The default test language is Spanish. Recovery exercises both mouse and keyboard paths, stale alerts and private server loss. Additional scenarios include `--activity`, `--board`, `--pending` and `--strip`. Use [restart.py](../Native/Telarmux/restart.py) for restart coverage. The [peer test](../Native/Telarmux/peers.py) uses a real Codex CLI with a loopback test provider. The [connector test](../Native/Telarmux/activity_hooks.py) needs Bun for OpenCode.

## Keep the app small

- Prefer a local event to a timer. A tab switch refreshes pane titles and status. The agent directory is read when a view needs it, a registration changes, a terminal attaches or the Mac wakes. The recovery test switches tabs eight times, then verifies external register, pause, resume and remove events with the directory closed.
- Keep MCP responses scoped to the requested facts. Run the [collaboration workload](../Native/Telarmux/BENCHMARKS.md#token-accounting) when changing the protocol. Check the returned information as well as token counts.
- Compare signed builds with identical inputs. Measure application bytes separately from the installer, compiler cache and checkout. Check typing, search and recovery alongside size. Keep benchmarks in the test runner.
- Both manuals use the current [offline gallery](../Native/Telarmux/guide/index.html). The [original HTML prototype and older screenshots](https://github.com/aldovegavergara-lang/telarmux/tree/telarmux-v1.1.6/Native/Telarmux) remain available in the release history.

## Standalone build comparison

Compare `9bac46c35e` with `abf9c39f9b` on the same Apple Silicon Mac. Use separate output directories and tagged CHECK builds as shown above. The release sizes below sum regular file bytes inside locally signed bundles. The library is a build input and never ships as a separate file.

| Item | Before | After |
| --- | ---: | ---: |
| Tracked files | 119 | 98 |
| Tracked content | 6.28 MB | 2.79 MB |
| Ghostty native static archive | 132.64 MB | 22.51 MB |
| Signed application | 17.84 MB | 15.27 MB |
| Directory reads for eight terminal switches with the drawer closed | 8 | 0 |
| Estimated tokens per synthetic peer exchange | 145 | 145 |

The recovery check also registers, pauses, resumes and removes a peer from outside the UI. Each change must appear with the drawer closed. The two manuals share twelve screenshots. The local MCP benchmark uses the same 30 clients, 1,200 jobs and o200k_base encoding. Its separate catalog costs 347 estimated tokens. No model inference is involved.

### Terminal workload

The default native workload opens 30 panes, then attaches 30 synthetic MCP transports. The group includes the app, 30 shells, tmux client and server, and the transports. These are individual observations. The first pair overlapped other build work. The repeat ran in reverse order without concurrent builds.

| Metric | First baseline | First candidate | Repeat baseline | Repeat candidate |
| --- | ---: | ---: | ---: | ---: |
| Physical footprint, 63 processes (MiB) | 188.49 | 168.00 | 186.07 | 168.21 |
| RSS, same group (MiB) | 327.61 | 327.97 | 330.08 | 328.06 |
| Idle CPU (%) | 0.024 | 0.077 | 0.101 | 0.062 |
| Median command echo (ms) | 4.71 | 4.62 | 4.57 | 4.59 |
| Median search, 20 trials (ms) | 14.06 | 12.76 | 12.68 | 12.74 |
| Search p95 (ms) | 14.75 | 17.87 | 17.15 | 14.76 |
| Long transcript, one search (ms) | 19.38 | 39.70 | 32.98 | 39.75 |

Both runs showed a lower physical footprint. RSS and idle CPU show no consistent improvement. Long-history search took longer in both candidate samples. The fixture emits 5,200 lines and runs once per launch. Treat this as a trade-off to monitor. The test also checks accents, pane identity, the latest 120 matches and a scrollback jump over 4,000 rows.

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

## Security checks

Use synthetic profiles and a private tmux server. The default native run checks clipboard restrictions and all four themes. The connector tests cover relative paths, links, backups and removal. Run the following after building the release and setting `APP` and `BIN` above. [cargo-audit](https://rustsec.org/) and Gitleaks are optional developer tools.

```sh
python3 Native/Telarmux/tools/test_release.py
python3 Native/Telarmux/activity_hooks.py "$APP/Contents/MacOS"
python3 Native/AgentMemory/tests/activity.py "$BIN"
python3 Native/AgentMemory/tests/kanban_stress.py "$BIN"
(cd Native/AgentMemory && cargo audit)
gitleaks dir --redact --no-banner .
```

The Rust advisory check covers the locked crates. It does not cover Zig, native libraries or installed CLIs. The release scanner rejects known SDK markers, local path prefixes, unexpected symlinks and private filenames. These checks cannot detect every secret or establish compliance. Review [data retention and trust boundaries](../Native/Telarmux/SECURITY.md) and follow [Apple’s distribution guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution) for public Developer ID builds.

## Package a verified build

Update the marketing and build versions in the build script, the guide and the gallery version text. Keep sample data synthetic. Test the actual release executable before packaging. The packager derives the filename from the app version, rejects instrumented copies and checks for local files and build paths. Verify the release tree and the final mounted volume separately. Review screenshots and release notes for private data before publishing.

```sh
CMUX_TAG=local Native/Telarmux/package.sh "$OUT" "$OUT/delivery"
python3 Native/Telarmux/check_guide.py "$OUT/delivery"
(cd "$OUT/delivery" && shasum -a 256 -c Telarmux-1.3.2-arm64.dmg.sha256)
```

Mount the image read-only, verify the app signature, run the guide checker against the mounted volume and open the offline tour. The delivery carries one English screenshot set. The Spanish material stays in the repository. Keep test profiles, personal data, credentials and transcripts out of commits and packages.
