# Telarmux benchmarks

[User guide](README.md) · [Reproduce the checks](https://github.com/aldovegavergara-lang/telarmux/blob/main/docs/telarmux-development.md) · [Historical results in Spanish](MEDICIONES.md)

## Codex memory with multiple terminals

Measured on Apple M1 Pro, 16 GiB, macOS 26.6.2, Codex CLI and server 0.172.0. Each additional terminal ran a real CLI in the same working directory, with its own synthetic conversation. A loopback provider returned a short, fixed reply. These numbers exclude Telarmux, the shell, tmux and the provider. They cover Codex processes after a reply.

| Open Codex sessions | Shared server, MiB | Isolated, MiB | Isolated minus shared, MiB |
| ---: | ---: | ---: | ---: |
| 1 | 64.0 | 36.7 | −27.3 |
| 3 | 116.5 | 110.5 | −6.0 |
| 5 | 167.4 | 188.6 | +21.2 |
| 10 | 295.4 | 397.2 | +101.8 |

**Method.** Start with the server package already installed. In a separate test home for each run, open 116 × 34 panes in stages of 1, 3, 5 and 10. Keep earlier clients open. Submit one unique synthetic message to each new client. Verify the replies, distinct local thread IDs and the process tree. Use bare Codex for shared mode and `codex --no-daemon` for isolated mode. Count the two background processes in shared mode. Wait four seconds after each stage and use the median of five summed physical footprint samples 550 ms apart, via the macOS `proc_pid_rusage` helper in `Native/AgentMemory/tests/measure.py`. The table averages two runs per mode. Adding the RSS of every process would count shared pages repeatedly.

**Trade-off.** Isolated mode keeps the foreground process linked to the correct conversation. The shared server used less memory with five or ten clients, but previously assigned a different terminal's prompt to the first tab. Keeping two runtime workers per client brought the ten-client sample down to 337 MiB. A synthetic shell tool confirmed that it inherited the worker limit, so Telarmux leaves child tool settings alone. Long histories, MCP servers, plugins, tool output and client versions can change these totals.

## Bookmark updates in 1.3.2

Run `python3 Native/Telarmux/recovery.py "$QA" --burst` with an isolated tagged check build. The fixture starts ten synthetic foreground clients with identical titles and directories, sends ten status changes per client, then changes the conversation ID in one process.

| Median of three runs | 1.3.1 | 1.3.2 |
| --- | ---: | ---: |
| Rewrites of unchanged bookmarks | 100 | 0 |
| Peak sampled footprint of app and direct telar helpers | 87.4 MiB | 82.5 MiB |
| App CPU time over the scenario | 0.88 s | 0.79 s |

The harness sampled the tagged app and direct telar child processes approximately every 3–5 ms. Short-lived peaks can be missed. The CPU figure covers the app process only. The check still requires a new conversation in the same process to replace its bookmark. The improvement comes from skipping repeated writes, serializing captures and refreshing the catalog once per batch. It does not reduce the resident cost of an open Codex CLI.

## Transcript search in 1.1.6

The previous search decoded and split a whole batch into strings before scanning the first pane. Version 1.1.6 checks pane boundaries in the raw bytes, decodes one pane at a time and stops decoding after 120 matches. Search also skips the foreground process lookup used for agent registration.

The table compares the 1.1.5 and 1.1.6 search functions in a standalone Swift harness built with `-Osize`. Each run used 16 synthetic panes of 5,000 rows, two warmups and ten timed searches for `cafe`. The input was already in memory. Peak process RSS includes the fixture. These timings exclude tmux startup, terminal capture and rendering.

| Fixture | Median before → after | Peak RSS before → after |
| --- | ---: | ---: |
| Mostly ASCII, two accented matches | 250.9 → 73.1 ms | 39.4 → 17.9 MiB |
| Multilingual text and emoji, two matches | 576.6 → 376.1 ms | 51.8 → 18.3 MiB |
| Every row matches | 36.9 → 0.8 ms | 15.4 → 7.9 MiB |

In a separate native test with 30 tmux panes, median search time was 12.9 ms and p95 was 16.4 ms for the shorter fixture. Checks confirmed the original pane and tab at both ends of two batches, the newest 120 rows on dense output and a scrollback jump of 4,056 lines. Run the default [test workload](https://github.com/aldovegavergara-lang/telarmux/blob/main/docs/telarmux-development.md#run-focused-tests) to exercise these cases.

## Window layout in 1.1.5

The previous title row centered the SwiftUI content 22 points below the top of the window. The native window buttons were centered at 16 points. The new compact row centers both at 20 points. Tests compare the three actual AppKit button frames with the row midpoint to within half a point in wide, narrow and collapsed layouts.

## Terminal workload

Local Apple Silicon samples from instrumented Swift builds without optimization. These are individual observations. Each run used a temporary home and private tmux server. The shipping build uses size optimization and occupies approximately 17 MiB on disk.

| 30 terminals | 1.1.4 | 1.1.5 alignment test |
| --- | ---: | ---: |
| Local search, median / p95 | 14.26 / 15.11 ms | 13.67 / 15.19 ms |
| Command to echo, median | 4.73 ms | 5.02 ms |
| Physical footprint, 33 processes | 128.34 MiB | 147.61 MiB |
| Physical footprint, 63 processes | 168.36 MiB | 187.57 MiB |

The first group includes the app, tmux server and client, and 30 shells. The larger group adds 30 MCP transports without model inference. The second run overlapped other build work. Its larger memory sample warrants a controlled comparison before attributing a change to the UI. The 20 search observations exclude typing debounce and display. Echo measures 12 commands through tmux. Physical footprint and resident set size are different metrics.

## Collaboration workload

The 1.1.4 delivery and installed binary completed 1,200 synthetic exchanges each. Thirty clients asked their next peer for 40 rounds. Each exchange used `ask`, `receive`, `reply` and `status` in sequence. The two runs took 2.15 and 2.66 seconds, with median latencies of 1.699 and 1.759 ms and p95 of 2.092 and 5.618 ms. These figures exclude provider inference. The second run recorded a 499,712-byte database file at the sampling point.

### Token accounting

The measured example used compact JSON, `tiktoken` 0.14.0 and `o200k_base`. Lookup arguments cost 9 estimated tokens, the directory result 58, request arguments 52 and the reply 26, totaling **145 tokens**. The separate tool catalog was 347 tokens. Provider billing can include instructions, history, tool wrappers, reasoning and the receiver's own turns.

From the repository root, set `BIN` to an absolute path to `telar`. Inside a fresh installed Telarmux pane, use `BIN="$TELARMUX_BIN"`. Install tiktoken in a test environment only if you use the optional token counter.

```sh
python3 Native/AgentMemory/tests/collaboration.py "$BIN" --agents 30 --rounds 40 --tokens
python3 Native/AgentMemory/tests/collaboration.py "$BIN" --mixed
```

The mixed workload checks that unrelated waiting peers receive no work while two clients exchange messages. Use identical inputs, model encoding, build settings and process counts for comparisons. Test real provider costs separately.
