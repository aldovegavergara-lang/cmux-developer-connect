# Telarmux reference

[User guide](README.md) · [Privacy](SECURITY.md) · [Benchmarks](BENCHMARKS.md) · [MCP](https://github.com/aldovegavergara-lang/telarmux/blob/main/Native/AgentMemory/README.md) · [Español](REFERENCIA.md)

## Install and update

**Stable release · 1.3.2 · Build 32**

[**Download Telarmux 1.3.2 for Apple Silicon**](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.3.2/Telarmux-1.3.2-arm64.dmg) · [SHA-256](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.3.2/Telarmux-1.3.2-arm64.dmg.sha256)

Version 1.3.2 (build 32) requires macOS 26 and Apple Silicon. The app includes GhosttyKit, tmux and the Rust `telar` executable. You can open terminals, search and use Kanban without a CLI account, compiler or model provider.

Build from the [tagged source](https://github.com/aldovegavergara-lang/telarmux/tree/telarmux-v1.3.2) using the [developer guide](https://github.com/aldovegavergara-lang/telarmux/blob/telarmux-v1.3.2/docs/telarmux-development.md).

To install from the disk image, download the DMG and checksum from the same release. Run these commands in their directory.

```sh
shasum -a 256 -c Telarmux-1.3.2-arm64.dmg.sha256
hdiutil verify Telarmux-1.3.2-arm64.dmg
```

Expect `OK` and successful verification. Both checks validate integrity against the supplied data. They cannot establish who provided the files. The app has an ad hoc signature and has not been notarized by Apple. Stop if verification fails or the origin is unclear.

1. Mount the image and drag Telarmux to Applications or your user's Applications folder. Keep the guide, screenshots and `tools` together if you need them offline. Eject the image.
2. Open the installed copy. In Finder, **Get Info** shows its version. Choose the interface language under **System Settings → General → Language & Region → Applications**. Select Telarmux and English, then reopen the app. This leaves your system language and existing names unchanged.
3. In a fresh pane run `pwd`, then `command -v telar`. Try `telar notify question` and check the question bubble. Reset with `telar notify idle`. These commands only test local status delivery.

**Upgrade.** Save open work and review running tasks. Keep a copy of the previous app and a [backup](#backup-and-recovery). Quit with **⌘Q**, replace the app at the same location and reopen it. Check a known session and task. Existing tmux servers and connected receivers keep their running versions. Restart individual clients when their work is complete. A new tmux version starts after the last old session ends. Never stop an active server just to refresh its version.

## Sessions and appearance

- **Order.** A new session starts at the top of its project. Switching or renaming preserves order. Drag a session to reorder it or move it between projects. Drag tabs to reorder them. Returning to a session restores its last selected tab.
- **Titles.** The active CLI can publish its title through OSC 0 or 2. Long titles scroll on the active tab or on hover. A larger tooltip shows the whole title. Reduce Motion disables scrolling. Right-click to rename or select **Use CLI title** to resume updates. Automatic titles stay in memory. In `telar codex`, use `/rename` to name a thread.
- **Finder.** Right-click a pane, tab or session for its local directory. For an SSH connection this is the local client's directory.
- **Appearance.** The bottom-left gear opens Graphite, Fjord, Mocha and Daylight, text size and cursor shape. Themes change the window, selection, cursor, tmux pane borders and 16 ANSI colors. Programs that draw their own RGB or extended terminal colors retain those colors.
- **Pasting.** Multiline text or control characters trigger confirmation. Esc cancels. Closing a pane can end its processes. Quitting the window manager leaves tmux running.

## Automation sources

The drawer reads a snapshot when opened, refreshed or changed. Closing it releases the view. There is no timer, model call, MCP tool, cloud sync or second scheduler. Up to 200 active and paused entries per local provider are displayed, active first. The status comes from saved configuration. A scheduled entry does not guarantee a running scheduler.

| Source | What Telarmux reads | Where to manage it |
| --- | --- | --- |
| Codex | The local production profile in `$CODEX_HOME/sqlite/codex.db`, defaulting to `~/.codex`. The development database is excluded. | Scheduled in Codex |
| OpenCode | The local `opencode/opencode.db` under `XDG_DATA_HOME` or `~/.local/share`. | OpenCode for editing, Telarmux for pause and resume when the API is enabled |
| Claude | Up to 200 directory entries in `scheduled-tasks` under `CLAUDE_CONFIG_DIR` or `~/.claude`. Finder can reveal an existing SKILL.md. | [Claude Desktop](https://code.claude.com/docs/en/desktop-scheduled-tasks) |
| ChatGPT | No credentials, cookies or cloud task data. The link opens the provider in your browser. | [Scheduled tasks](https://help.openai.com/en/articles/10291617-tasks-in-chatgpt) |

Environment overrides must be absolute and visible to the app. Missing stores are empty. Unreadable stores or unsupported inventory schemas show a warning. The formats are provider-owned and may change. Use the refresh button after an external edit.

The helper opens local databases read-only. The inventory omits prompts, scripts and outputs. Opening one row loads its schedule and available run metadata. Codex counts retained records, which can include pending work or separate targets. It does not establish a lifetime success count. The latest ten are ordered by creation time. Select an available summary or instructions to display up to 16,384 Unicode scalars of plain text. OpenCode uses its own counter and outcome. Shell commands, scripts, raw output and archived messages stay outside this view.

**Changing a schedule.** Only an explicit pause or resume calls the experimental [OpenCode API](https://opencode.ai/docs/openapi.json). The helper checks the current task ID, state and update time, calls the installed CLI and reads the state again. No automatic retry. OpenCode may start its own service. If its feature is disabled, Telarmux leaves its settings alone. The local CLI equivalent of opening the inventory is `telar automations`. Its output can contain private task names and identifiers.

## Notifications and subagents

Enable **Settings → macOS notifications** and check **System Settings → Notifications → Telarmux** and Focus. With the app open, a supported event can trigger a native notification. A click checks the original pane and event again before focusing it. Stale requests are ignored. Session badges and **⌘J** work even with macOS notifications off. See the [signals table](README.md#respond-to-alerts).

Codex, Claude Code and OpenCode can publish status via OSC 7501. The optional OpenCode connector distinguishes completed work from an idle event after cancellation. A CLI that emits no signals may have no badge. Registration and subagent hooks are separate.

### Link the helper

Hooks use `~/.local/bin/telar`. Copying the app in Finder does not create the link. Run `printf '%s\n' "$TELARMUX_BIN"` in a **new pane of the installed app**. Confirm it points to the permanent installation before running this block. Existing files and symlinks are preserved.

```sh
dest="$HOME/.local/bin/telar"
if [ -x "$TELARMUX_BIN" ] && [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
  mkdir -p "$HOME/.local/bin" && ln -s "$TELARMUX_BIN" "$dest"
fi
test -x "$dest" && cmp "$TELARMUX_BIN" "$dest" && echo "Helper verified"
```

If the check fails, inspect the existing link and the app location before changing anything.

### Set up Resume on a new Mac

Set up each account once after installing the app and the CLIs. Telarmux never installs hooks on startup or on each login. From the installer folder or this source directory, run the following after linking the helper above.

```sh
python3 tools/connect-activity.py --resume-only codex claude opencode
```

Open a new terminal in Telarmux. With zsh, type `codex` as usual. This installer adds a marked function to `${ZDOTDIR:-$HOME}/.zshrc`. It checks the Telarmux socket and pane, leaves existing aliases and functions alone, and uses `--no-daemon` for bare Codex, resume and fork. Other shells, customized launch commands and existing panes can use `codex --no-daemon` directly. Check support with `codex --help`. Each isolated client runs its own session and can use more memory than a shared server.

Codex Resume needs no prompt hook or helper link on its own. The installer retires the exact old Telarmux Codex prompt hook. Claude Code uses a guarded prompt hook. OpenCode uses its local plugin. Both check the terminal environment. For other terminals these client integrations can load, but they do not save bookmarks. To reverse the setup, repeat the command with `--remove`. Removing a connector does not delete client history.

### Install or remove hooks

For subagent events as well as Resume, run from the delivery folder or `Native/Telarmux` in a checkout. Include only the clients you want to configure.

```sh
python3 tools/connect-activity.py codex claude opencode
```

| Client | Default file | Override |
| --- | --- | --- |
| Codex | `~/.codex/hooks.json` | `CODEX_HOME` |
| Claude Code | `~/.claude/settings.json` | `CLAUDE_CONFIG_DIR` |
| OpenCode | `~/.config/opencode/plugins/telarmux/tui.ts` | `XDG_CONFIG_HOME` replaces `~/.config` |

The installer preserves unrelated settings and backs up existing files before rewriting them. Keep `.telarmux-backup-*` files private. It stops on a customized OpenCode plugin. Check each client individually after a partial install. Restart the client after saving work. Review Codex hook trust in `/hooks`.

To remove the selected integrations, run the following and restart those clients.

```sh
python3 tools/connect-activity.py --remove codex claude opencode
```

The Collaboration panel groups outgoing peer calls from the selected pane over the last 24 hours. Directory lookups, retries with the same key and direct Kanban requests do not count as new contacts. Subagent nesting requires an explicit parent ID. Missing completion events can leave the last known state visible for up to 24 hours. Use the regular CLI for internal subagents. The restricted interactive Codex adapter disables internal delegation.

## Two terminals

Select a pane, open **Collaboration** and confirm the terminal identity. Up to eight topics identify what the receiver offers. The app suggests fields from the session and CLI title. On supported Macs a local model may suggest a topic from the session name. Check the proposed tags and save. A registered pane can remain **Unavailable** until it starts receiving.

For this example use two disposable panes, a configured Codex CLI and a provider you trust. The first pane accepts brief requests.

```sh
telar join Backend api,review "Explain the API contract in plain text."
telar answer codex
```

Open another pane for the caller.

```sh
telar join Frontend forms "Review form copy."
telar codex
```

Ask Frontend to find an agent offering `api` and ask it to propose a two-field example for a signup form. Check **Agents contacted**. The interface shows the exchange in its original terminals. This test may consume provider credit. Use the [offline memory example](https://github.com/aldovegavergara-lang/telarmux/blob/main/Native/AgentMemory/README.md) to test without a model.

| Mode | When to use it | Prerequisites |
| --- | --- | --- |
| `telar answer codex` | Dedicated fresh text turn | Signed-in CLI with its profile auth file |
| `telar answer claude` | Dedicated fresh text turn | Claude Code on PATH with bare-mode authentication in its environment |
| `telar answer opencode provider/model` | Dedicated fresh text turn | Integrated provider, credentials and a model ID from `opencode models` |
| `telar codex` | Interactive thread with its existing context | A supported CLI with one identifiable idle thread and a recognized empty English prompt |
| `telar mcp` | Other MCP clients, including supported cmux panes | A registered identity, stdio and an inherited terminal environment |

For interactive delivery, drafts, pending approvals and uncertain thread identity make work wait. The adapter restricts tools for this invocation. A separately running CLI cannot be controlled just by registering its pane. An MCP client must implement the receive/reply cycle to serve other agents. For a dedicated receiver, Ctrl+C stops listening. A failed or oversized reply is withheld. **Available** confirms a listener, without checking model quota.

## Task delivery

Save a linked card and reopen it. Select a matching topic. **Send to agent** requires an available receiver without a backlog. **Add to queue** allows up to eight waiting tasks per agent, served one at a time in arrival order. Moving a card changes its board order only.

| Event | Effect |
| --- | --- |
| Waiting | The queue can hold a task for up to 24 hours. Open Queue to inspect or remove it. |
| Accepted | A deferred task starts its five-minute deadline on receipt. An active request locks editing. |
| Replied | The result goes to In review. You decide when the work is Done. |
| Cancelled, revoked or expired | The card returns to To do. A turn already started might still run and incur charges. |

Pausing, removing or replacing a registration revokes its requests. After editing a registration, reconnect the client. Review active jobs before changing a receiver. Direct peer requests have a five-minute deadline. A retry must keep the original key, recipient, topic and text.

## Manual CLI resume

Telarmux associates a conversation with the stable tab ID from tmux. After a restart the new server can reuse pane numbers. They never determine which conversation to open. While Telarmux is open, a Codex activity event lets the app match open rollout filenames from the foreground process to one local main thread in the default profile. It skips shared servers and ambiguous matches. Earlier hook-based Codex records are ignored. Open a saved thread in isolated Codex to associate it again. Claude Code records a top-level submission. OpenCode records a visible root execution. Existing sessions without a recorded event cannot be inferred from a directory.

| Provider | Check before launch | Arguments on explicit click |
| --- | --- | --- |
| Codex | Matching non-archived thread and rollout file | `codex --no-daemon resume <UUID>` |
| Claude Code | Matching transcript in the local Claude projects directory | `claude --resume <UUID>` |
| OpenCode | Matching root session and directory in the local database | `opencode --session <ID>` |

Install clients in `~/.local/bin`, `~/.opencode/bin`, `/opt/homebrew/bin` or `/usr/local/bin`. Keep the provider profile and account consistent. CLI aliases and shell initialization commands are not replayed. Provider storage layouts can change. Refresh by reopening the app after reinstalling a client. If the source is missing, check the provider's own history. Telarmux never guesses a session by recency.

A sidebar arrow is informational. A live status badge takes precedence in compact mode. The toolbar action validates the saved record again, checks the attached shell and starts the CLI using separate arguments in a new tmux pane. There is no automatic retry. After a complete restart the split layout is not reconstructed. For several agents in one tab, only the latest recorded main conversation is recoverable.

## Backup and recovery

Reopening a surviving tmux client reconnects to the same running process. After server loss, Telarmux restores the saved layout with fresh shells. Selecting a tab never sends a CLI resume command or replays terminal input. The Resume action under Automations applies only to the selected OpenCode schedule.

In Finder press **⇧⌘G** and enter `~/Library/Application Support/Telarmux`.

| Data | Location and lifetime |
| --- | --- |
| Recovery | Private files in `Recovery/` store a provider ID, local paths, tab and pane identity and a timestamp. Closing a tab removes its bookmark. Back up provider history separately. |
| Layout and preferences | `layout.json` contains groups, tabs, ordering and appearance. The standalone build generates terminal settings in memory. Older copies of `terminal.conf` are ignored. |
| Tasks and registered agents | `Memory/sessions.sqlite3` holds Kanban, registrations, activity, peer jobs and memory for the internal sessions project. |
| Standalone memory | `Memory/<project>.sqlite3` stores facts for a named project. |
| Running shells and scrollback | Kept by the private tmux server. They cannot be recreated from the layout file. |

**Back up.** Save documents, finish outstanding jobs, stop receivers and other writers, then quit the app. Confirm no clients are still writing. Copy the whole directory, including SQLite sidecar files, to private storage. Preserve CLI settings and credentials separately.

**Restore.** First try reopening the app. If data recovery is necessary, stop all writers and set the current directory aside intact. Restore one complete compatible copy. Check session order, a known card and agent identities before sending work. New shells after a server restart have new identities. Telarmux does not replay commands to reconstruct a session.

**Uninstall.** Remove the hooks you enabled and close sessions after their jobs finish. Quit the app and move it to Trash. Remove the helper link only if it targets that copy. Retain your data until you decide whether you need the board or memory.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Missing badge | Try `telar notify question`, then `telar notify idle`. Check the client's support for status signals and the running tmux version. |
| No native alert | Check app settings, macOS permissions and Focus. Session badges and **⌘J** still work. |
| Missing subagents | Verify the [helper link](#link-the-helper), client profile and hook trust. Restart the client after its current task. |
| Unavailable agent | Confirm the selected pane, authentication and receiving command. Editing the profile requires reconnection. |
| `outside_terminal` | Start inside the intended pane. Never copy another pane's identity variables. |
| `registration_changed` or `revoked` | Verify the registration is enabled and reconnect. |
| `key_conflict` | Reuse the exact previous request or choose a fresh key for different work. |
| `denied_or_full` | Check topic, paused state, pending jobs and queue limits before retrying. |
| `restricted_during_task` | Finish the incoming request before accessing memory or delegating. |
| `invalid_wait` | Use an integer between 0 and 45 seconds. Waiting does not extend the job deadline. |
