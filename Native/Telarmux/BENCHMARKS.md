# Telarmux benchmarks

[User guide](README.md) · [Reproduce the checks](https://github.com/aldovegavergara-lang/cmux-developer-connect/blob/developer-connect/docs/telarmux-development.md) · [Historical results in Spanish](MEDICIONES.md)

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
