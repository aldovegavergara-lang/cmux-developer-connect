<div align="center">

# Telarmux

**A native macOS terminal for working with multiple coding agents.**

Apple Silicon · macOS 26 · Swift · Ghostty · tmux · Rust · SQLite FTS5

**Stable release · 1.3.2 · Build 32**

[**Download Telarmux 1.3.2 for Apple Silicon**](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.3.2/Telarmux-1.3.2-arm64.dmg) · [SHA-256](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.3.2/Telarmux-1.3.2-arm64.dmg.sha256)

[**Start here**](Native/Telarmux/README.md) · [Install](Native/Telarmux/REFERENCE.md#install-and-update) · [Build](docs/telarmux-development.md) · [MCP](Native/AgentMemory/README.md) · [Dependencies](docs/dependencies.md) · [Agent index](llms.txt) · [Español](README.es.md)

[![Telarmux 1.3.2 with a unified title bar, terminal tabs and live session badges](Native/Telarmux/guide/terminal.png)](Native/Telarmux/README.md)

</div>

Run Codex, Claude Code, OpenCode or a plain shell in real terminal panes. Group sessions by project, search their output, and return to the pane that needs a decision. Keep a private task board even if you never connect a model.

**New in 1.3.2** — [Resume a saved conversation](Native/Telarmux/README.md#resume-a-conversation) when you choose. Inspect local automations and see which terminals need attention. [Read the memory measurements](Native/Telarmux/BENCHMARKS.md).

The app is signed locally and has not been notarized by Apple. [Verify the download before installing](Native/Telarmux/REFERENCE.md#install-and-update).

## Our three pillars

When trade-offs arise, we make decisions in this order.

1. **Quality and reliability.** Keep typing responsive, preserve sessions across restarts and test recovery, privacy and permissions before shipping.
2. **Token efficiency.** Keep search local. Agents request only the facts they need through MCP. Telarmux never adds terminal history to a prompt automatically.
3. **A lightweight Mac app.** Favor simple native code and event-driven updates. Measure memory, CPU and disk use with real terminals open and while idle.

[See how we measure these priorities](Native/Telarmux/BENCHMARKS.md).

## Find your way around

| [Find output across sessions](Native/Telarmux/README.md#search-and-switch) | [See agent activity](Native/Telarmux/README.md#connect-an-agent) |
| --- | --- |
| [![Search results grouped by session and transcript](Native/Telarmux/guide/search.png)](Native/Telarmux/guide/search.png) | [![Agent calls and subagent hierarchy in Collaboration](Native/Telarmux/guide/agents.png)](Native/Telarmux/guide/agents.png) |
| **⌘K** searches names, CLI titles and tmux history. | **⇧⌘M** shows the current pane, peers and subagents. |

| [Plan work with or without a session](Native/Telarmux/README.md#organize-tasks) | [Follow permission requests and questions](Native/Telarmux/README.md#respond-to-alerts) |
| --- | --- |
| [![Kanban board with linked and personal tasks](Native/Telarmux/guide/kanban.png)](Native/Telarmux/guide/kanban.png) | [![Permission and question badges on the compact sidebar](Native/Telarmux/guide/compact.png)](Native/Telarmux/guide/compact.png) |
| Queue a request or keep the task local. | **⌘J** takes you to the original pane. |

After a restart, [resume a saved conversation](Native/Telarmux/README.md#resume-a-conversation) with the orange **Resume** button. Selecting a tab never runs a CLI resume command.

Open **Window → [Automations](Native/Telarmux/README.md#inspect-automations)** to check local schedules, review recent runs or pause an OpenCode automation. The terminal stays in view.

## For coding agents

Start with [llms.txt](llms.txt) for direct links to the source, protocol and tests. Read [AGENTS.md](AGENTS.md) before editing. The app and its local service build without the cmux application or servers.

| Goal | First stop |
| --- | --- |
| Change the macOS window, terminal, search or sidebar | [Native/Telarmux](Native/Telarmux) · [Architecture and tests](docs/telarmux-development.md) |
| Integrate a CLI, register a peer or query memory | [Native/AgentMemory](Native/AgentMemory) · [MCP contract and example](Native/AgentMemory/README.md) |
| Check what leaves a pane | [Data boundaries](Native/Telarmux/SECURITY.md) · [Sharing a memory revision](Native/AgentMemory/README.md#share-one-revision) |
| Reproduce token, RAM or CPU measurements | [Benchmarks and methodology](Native/Telarmux/BENCHMARKS.md) |

Terminal history stays separate from agent memory. Agents retrieve selected facts on demand. A task sent to an external CLI can use its configured model provider and incur charges.

## Repository lineage

Telarmux grew out of [cmux](https://github.com/manaflow-ai/cmux). The [previous source tree](https://github.com/aldovegavergara-lang/telarmux/tree/telarmux-v1.1.6) preserves the original projects. This checkout builds Telarmux only. See the [license](LICENSE) and [third-party notices](THIRD_PARTY_LICENSES.md).
