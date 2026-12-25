<div align="center">

# Telarmux

**A native macOS terminal for working with multiple coding agents.**

Apple Silicon · macOS 26 · Swift · Ghostty · tmux · Rust · SQLite FTS5

[**Download Telarmux 1.1.6 for Apple Silicon**](https://github.com/aldovegavergara-lang/cmux-developer-connect/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg) · [SHA-256](https://github.com/aldovegavergara-lang/cmux-developer-connect/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg.sha256)

[**Start here**](Native/Telarmux/README.md) · [Install](Native/Telarmux/REFERENCE.md#install-and-update) · [Build](docs/telarmux-development.md) · [MCP](Native/AgentMemory/README.md) · [Agent index](llms.txt) · [Español](README.es.md)

[![Telarmux 1.1.6 with a unified title bar, terminal tabs and live session badges](Native/Telarmux/guide/terminal.png)](Native/Telarmux/README.md)

</div>

Run Codex, Claude Code, OpenCode or a plain shell in real terminal panes. Group sessions by project, search their output, and return to the pane that needs a decision. Keep a private task board even if you never connect a model.

**New in 1.1.6** — Transcript search decodes one pane at a time to reduce peak memory use. [See the measurements](Native/Telarmux/BENCHMARKS.md). The disk image is ad hoc signed and has not been notarized by Apple. [Verify it before installing](Native/Telarmux/REFERENCE.md#install-and-update). The Developer Connect preview installs a separate app.

## Find your way around

| [Find output across sessions](Native/Telarmux/README.md#search-and-switch) | [See agent activity](Native/Telarmux/README.md#connect-an-agent) |
| --- | --- |
| [![Search results grouped by session and transcript](Native/Telarmux/guide/search.png)](Native/Telarmux/guide/search.png) | [![Agent calls and subagent hierarchy in Collaboration](Native/Telarmux/guide/agents.png)](Native/Telarmux/guide/agents.png) |
| **⌘K** searches names, CLI titles and tmux history. | **⇧⌘M** shows the current pane, peers and subagents. |

| [Plan work with or without a session](Native/Telarmux/README.md#organize-tasks) | [Follow permission requests and questions](Native/Telarmux/README.md#respond-to-alerts) |
| --- | --- |
| [![Kanban board with linked and personal tasks](Native/Telarmux/guide/kanban.png)](Native/Telarmux/guide/kanban.png) | [![Two pending requests in the attention inbox](Native/Telarmux/guide/inbox.png)](Native/Telarmux/guide/inbox.png) |
| Queue a request or keep the task local. | **⌘J** takes you to the original pane. |

## For coding agents

Start with [llms.txt](llms.txt) for direct links to the source, protocol and tests. Read [AGENTS.md](AGENTS.md) before editing. **Telarmux lives in two directories** in this fork.

| Goal | First stop |
| --- | --- |
| Change the macOS window, terminal, search or sidebar | [Native/Telarmux](Native/Telarmux) · [Architecture and tests](docs/telarmux-development.md) |
| Integrate a CLI, register a peer or query memory | [Native/AgentMemory](Native/AgentMemory) · [MCP contract and example](Native/AgentMemory/README.md) |
| Check what leaves a pane | [Data boundaries](Native/Telarmux/SECURITY.md) · [Sharing a memory revision](Native/AgentMemory/README.md#share-one-revision) |
| Reproduce token, RAM or CPU measurements | [Benchmarks and methodology](Native/Telarmux/BENCHMARKS.md) |

Terminal history stays separate from agent memory. Agents retrieve selected facts on demand. A task sent to an external CLI can use its configured model provider and incur charges.

## Repository lineage

This independent fork of [manaflow-ai/cmux](https://github.com/manaflow-ai/cmux) also maintains **cmux Developer Connect**, the remote-sharing application. [Developer Connect installation and features](README.developer-connect.md) · [Upstream documentation](README.upstream.md) · [License and server exceptions](LICENSE) · [Third-party notices](THIRD_PARTY_LICENSES.md).
