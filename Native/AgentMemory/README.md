# Telarmux • Local MCP server

[User guide](../Telarmux/README.md) · [Two-terminal example](../Telarmux/REFERENCE.md#two-terminals) · [Data boundaries](../Telarmux/SECURITY.md) · [Español](README.es.md)

The Rust binary builds as `cmux-memory` and ships as `telar`. Each stdio process has one trusted launch context. It accepts one JSON-RPC message per line, up to 16 KiB per frame. The memory server makes no model calls.

| Goal | Start | Identity |
| --- | --- | --- |
| Private memory only | `telar serve atlas backend` | The trusted launcher chooses project `atlas` and agent `backend`. |
| Memory and peer collaboration | `telar mcp` | The current registered pane determines identity in project `sessions`. |
| Receive brief text tasks | `telar answer codex`, `telar answer claude`, `telar answer opencode provider/model` | One fresh turn per job, billed by the configured provider where applicable. |
| Interactive Codex thread | `telar codex` | Uses the chosen thread's existing context with restricted tools. |

## Connect a terminal client

Register the current pane in Collaboration or run `telar join Backend api,review "Explain only."`. In the client, set the MCP transport to **stdio**, command to the absolute path from `command -v telar` and argument list to `["mcp"]`. Launch one server per registered pane. It must inherit its own terminal environment. For a cmux surface this includes the workspace and surface identifiers. tmux also requires its server and pane context.

Negotiate `initialize`, then send `notifications/initialized`. Use `tools/list` to verify the available tools. The standalone server exposes `remember` and `recall`. A registered session also exposes `peer`. A listening client must implement receive and reply or use a dedicated receiver. Starting the transport alone does not automatically answer tasks.

## Try memory without a model

Run in a Telarmux shell. This example creates a temporary home inside a subshell. It leaves a sample SQLite database in that temporary directory. For a standalone build replace the BIN assignment with `BIN="$PWD/target/release/cmux-memory"` from this directory.

```sh
(
  set -eu
  BIN="$(command -v telar)"
  HOME="$(mktemp -d)"
  export HOME
  "$BIN" serve demo backend <<'MCP'
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"demo","version":"1"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"remember","arguments":{"key":"signup","text":"Phone is optional.","ttl_seconds":3600}}}
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"recall","arguments":{"query":"phone","limit":1}}}
MCP
)
```

Expect response IDs 1, 2 and 3. The fresh database returns revision 1, then the fact “Phone is optional.” The initialization notification has no response.

## Memory contract

- Project, agent and key identifiers use 1–48 lowercase ASCII letters, digits, underscores or hyphens. A fact holds up to 640 UTF-8 bytes of text, up to 128 bytes of source and an optional TTL of 1–31,536,000 seconds. Each project permits 2,048 live notes per agent.
- `recall` searches keys and text with SQLite FTS5 and BM25. It handles Latin accents. A fallback can omit common Spanish connectors while preserving negation. Use actual keywords. This is lexical search.
- Use `limit: 1` for a single fact. The default is three results, maximum five, subject to a 1,536-byte JSON text budget. Empty results return `[]`. Bytes and tokens measure different things.
- Repeating a permanent note with identical text and source preserves its revision. Replacing content, changing source or renewing expiry creates a revision and resets grants. Expiry affects reads immediately. Writes reclaim expired facts in batches.

## Share one revision

Administrative operations run outside MCP. Inspect the note and verify its revision first. Replace `17` below with the actual revision. Each line is an independent operation.

```sh
telar inspect atlas backend signup
telar share atlas backend 17 frontend
telar revoke atlas backend 17 frontend
telar forget atlas backend 17
```

Sharing grants one reader access in the same project. Revocation blocks later reads. Forget removes that revision logically. Previously returned data can remain with a client. Protect the macOS account and the storage directory.

## Peer requests

These are **arguments to the peer tool**. Substitute the returned peer and job IDs. Only the recipient may receive and reply.

| Operation | Example |
| --- | --- |
| Find a topic | `{"op":"find","cap":"api"}` |
| Ask once and wait | `{"op":"ask","to":"PEER_ID","cap":"api","text":"Which fields are required?","key":"signup-1","wait":30}` |
| Receive | `{"op":"receive","wait":40}` |
| Reply | `{"op":"reply","id":1,"text":"Name and email."}` |
| Check a pending request | `{"op":"status","id":1,"wait":30}` |
| Cancel | `{"op":"cancel","id":1}` |

Prefer a topic lookup over listing every registration. The default prioritizes ready peers and returns at most five. Wait for a reply instead of polling through model turns. Use the same key, recipient, capability and text to retry the same request within retention. A distinct request needs a new key. Requests and replies are bounded to 960 bytes each. See [request errors](../Telarmux/REFERENCE.md#troubleshooting).

## Build and test

From this directory with Rust stable 1.89 or later, Xcode tools and a default Cargo target directory, run the following.

```sh
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo +stable build --release --locked
cargo +stable test --release --locked --test stdio
cargo +stable clippy --locked --all-targets -- -D warnings
python3 tests/measure.py target/release/cmux-memory
```

SQLite with FTS5 is bundled. Measurement fixtures use temporary data. For the optional JSON token count use `--tokens` with tiktoken installed in the test environment. [Methods and results](../Telarmux/BENCHMARKS.md)
