# Telarmux security and privacy

[User guide](README.md) · [Configuration](REFERENCE.md) · [Spanish review history](SEGURIDAD.md)

[Dependency inventory and advisory review](https://github.com/aldovegavergara-lang/telarmux/blob/main/docs/dependencies.md)

## Before connecting an agent

- Use a separate receiver pane for each role. Check the executable, credentials, model and provider. A local installation can still make paid provider calls through the selected CLI.
- Limit topics and enable only the tools the client needs. A written instruction such as “read only” guides the model. The client configuration enforces actual tool permissions.
- Keep secrets out of titles, tasks, agent notes and prompts. Treat model replies, memory results and terminal output as untrusted data. Review changes before applying them.

## Where data goes

Telarmux includes no product analytics or automated crash uploader. The terminal engine is compiled with crash reporting disabled. Local status badges and optional agent events support the interface. The operating system and tools you run in the terminal have their own privacy settings.

| Action | Data used | Scope |
| --- | --- | --- |
| Search with ⌘K | Session names, tab titles and available tmux history | Local search. The app does not insert results into prompts. |
| Resume a conversation | Codex uses open rollout filenames from the foreground process and local thread metadata. Claude Code and OpenCode use local connectors. Records contain the tab, pane identity, CLI, conversation ID, profile and paths. Input text and transcript contents are excluded. | Selecting a tab does not launch an agent. Resume rechecks local history and passes the exact ID to the CLI without injecting terminal input. |
| Inspect automations | Local Codex and OpenCode names, schedule metadata and status. Expanding a task reads recent records. Instructions and available summaries load only on explicit disclosure. | The app renders plain text locally and leaves the provider databases in place. No automation reader is exposed through MCP. |
| Pause or resume a schedule | OpenCode task ID and desired state | The local OpenCode CLI controls scheduling. Future runs can incur provider charges. |
| Create a card | Task fields, including notes and checklists | Local SQLite until you explicitly delegate. Linking alone sends nothing. |
| Suggest an agent | Session name and CLI title for local rules | An optional on-device topic suggestion uses the session name only. |
| Send a card | Title and description, topic and receiver instructions | The configured CLI may transmit these to its model provider. |
| Recall a fact | Selected matching facts from the current identity and shared revisions | Returned only on a tool request. A client may include results in a model turn. |
| Record activity | Peer request metadata and client lifecycle events | The activity panel uses local data. Client hooks change the selected clients' configuration. |
| Click a notification | Pane identity and event | Rechecked before focusing. The user grants permission or answers in the terminal. |

## Trust boundaries

**Storage.** SQLite databases under `~/Library/Application Support/Telarmux/Memory` have no application-level encryption. The protocol scopes facts by project and identity, but a process with unrestricted access to your macOS account can read files or invoke administrative commands. Deletion is logical. Keep backups private. A project group in the sidebar is an organizational label.

**Retention.** Pending requests are stored locally. Peer jobs are eligible for cleanup 24 hours after creation. Subagent events expire 24 hours after their last update. Cleanup runs when the service is used again. **A result saved on a Kanban card stays with that card** after the job is removed. Deleting a card is a logical operation and backups may retain copies. Memory facts have their own optional expiry. Revocation prevents future reads through the tool but cannot recall data already received.

**Delegation.** The receiver checks live identity, registration and topic. While handling incoming work, the MCP layer blocks memory access and further delegation. The interactive Codex adapter keeps restrictions through cancellation until the thread becomes idle. Existing thread context can still influence replies. Prefer a fresh dedicated receiver for separate requests.

**CLI execution.** Dedicated receivers use temporary profiles and restricted text turns. Codex uses a restricted profile, Claude Code uses bare mode with an empty tool list, and OpenCode runs a separate server with denied permissions. Authentication still comes from the configured client. A forced exit can leave temporary data. A compromised local executable retains the privileges of your user account. Recheck behavior when upgrading a CLI.

**Terminal settings.** The standalone build passes generated settings directly to Ghostty. It rejects configuration errors and checks both clipboard permissions before starting a terminal or applying a change. The restrictions cover terminal control sequences. Explicit user copy and paste remain available. Older releases may have left a `terminal.conf` file. This build ignores it.

**Connector settings.** The opt-in installer requires absolute configuration paths. It refuses to read a symbolic link or a nonregular file at the settings or plugin filename. Parent directories and the current macOS account must be trusted. Private backups can include settings from other tools.

**Distribution.** The local build is ad hoc signed. A checksum verifies against the supplied digest and a valid local signature detects bundle changes. Neither establishes the publisher's identity. The package is not Apple-notarized.

## Troubleshooting safely

Reproduce the problem in a disposable pane. Report the app and CLI versions, receiver mode, steps, expected outcome and redacted error. Omit real transcripts, SQLite files, environment dumps, hook backups, private paths and screenshots of personal sessions. [Backup and recovery](REFERENCE.md#backup-and-recovery)
