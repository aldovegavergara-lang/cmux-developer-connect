# Telarmux for Mac

These sources build **1.3.0** (build 30). The older 1.1.6 installer lacks these dependency updates.

[**Download Telarmux 1.1.6 for Apple Silicon**](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg) · [SHA-256](https://github.com/aldovegavergara-lang/telarmux/releases/download/telarmux-v1.1.6/Telarmux-1.1.6-arm64.dmg.sha256)

[Install or update](REFERENCE.md#install-and-update) · [Agent setup](#connect-an-agent) · [Keyboard shortcuts](#keyboard-shortcuts) · [Troubleshooting](REFERENCE.md#troubleshooting) · [Security](SECURITY.md) · [Benchmarks](BENCHMARKS.md) · [Español](README.es.md)

Telarmux combines a native Ghostty terminal with persistent tmux sessions. You can run any shell or CLI. Agent registration, notifications and delegation are optional. The local build requires Apple Silicon and macOS 26.

![The Storefront project with two tabs and six sample tests in a terminal](guide/terminal.png)

All screenshots use synthetic sessions and output. Open [guide/index.html](guide/index.html) from a local checkout or disk image for the offline tour. Use the arrow keys to navigate, click a screenshot to enlarge it and press Esc to close it.

## Your first two terminals

1. Open Telarmux and run `pwd`. The **folder** at the bottom of the sidebar creates a project group. A project contains sessions, each session has tabs, and each tab can contain several terminal panes.
2. Click **+** or press **⌘N**. Type a session name and press Return. The new session goes to the top of its group. Right-click **+** to pick another group. Esc cancels before a shell starts.
3. Press **⌘T** for another tab or **⌘D** to split the current one. Right-click a pane and select **Open in Finder** to open its local directory.
4. Hover over an icon to reveal its label and shortcut. The **gear** at the bottom left opens Settings. Try [Daylight](guide/light.png) to change the app and the terminal palette together.

[See the inline session editor](guide/session.png) · [Tab titles, sorting and appearance](REFERENCE.md#sessions-and-appearance)

## Search and switch

Press **⌘K** and type part of a session name, tab title or terminal line. The search ignores accents. Arrow keys select a result. Return opens the session or enters tmux copy mode on that line. Press **q** to resume typing in the shell. Esc dismisses search and preserves an open Kanban draft.

![Inventory matches a session and a line of terminal output](guide/search.png)

Search reads the screen and up to 5,000 retained rows per pane. Interactive programs using an alternate screen may leave no searchable history. Agent memory is separate.

## Respond to alerts

**⌘B** reduces the sidebar to [initials and status badges](guide/compact.png). For a floating strip over another application, choose **Window → Show sessions only**. Drag the handle to move it. Click an initial to return to its session or use the arrows to restore the window. A dot on the arrows means a Kanban reply is ready. Right-click the arrows to choose a card.

| Strip | Session badges |
| --- | --- |
| <img src="guide/strip.png" width="54" alt="Floating strip with seven sessions"> | <img src="guide/compact.png" width="640" alt="Pending requests on the compact sidebar"> |

Press **⌘J** to visit permissions first, then questions, other alerts, finished work and cards awaiting review. Click a notification to focus the original pane. You still decide how to answer in the terminal. Right-click a session with an alert and choose **Mark as read** to dismiss just that event. Opening a completion clears it automatically.

| Badge | Meaning | Example signal from a CLI hook |
| --- | --- | --- |
| Gears | Working | `telar notify working` |
| Hand | Permission required | `telar notify permission` |
| Question bubble | Waiting for input | `telar notify question` |
| Triangle | Other terminal alert | Check the originating pane. |
| Green check | Task finished | `telar notify done` |
| No badge | Idle or no signal | `telar notify idle` |

[Set up macOS notifications and client hooks](REFERENCE.md#notifications-and-subagents)

## Resume a conversation

After you [enable the connectors](REFERENCE.md#notifications-and-subagents), submit a message in a Codex, Claude Code or OpenCode terminal. In Codex, use `/hooks` to review and trust the Telarmux **UserPromptSubmit** entry before submitting. Each tab remembers its most recent supported main conversation. For independent recovery, use one tab per conversation.

![Resume at the top right, with passive indicators beside three synthetic sessions](guide/resume.png)

- **Still running** — Telarmux reconnects to the live tmux process. The Resume button stays hidden.
- **After a cold restart** — Select a session with the orange arrow, then the tab you want. Hover over **Resume** to check the provider, conversation or local session name and last activity. Only pressing **Resume** launches the saved conversation.
- **After a click** — The CLI opens in a zoomed pane at the saved directory. The original shell keeps any unsubmitted text. Exit the resumed CLI to return to the shell.

A missing conversation, CLI or directory can prevent recovery. Selecting tabs, opening the floating strip, waking the Mac and receiving notifications never send a prompt. The provider may charge for activity after you resume. [Recovery and limits](REFERENCE.md#manual-cli-resume)

## Inspect automations

Open **Window → Automations** and choose **Active** or **Paused**. Expand a task to see its schedule, last run and available history. Select **Instructions** or an individual run with a disclosure arrow to read its text locally. Refresh with the circular arrow. Close the drawer with ×.

![A scheduled task and its recent runs beside a live terminal](guide/automations.png)

- **Codex** shows up to ten recent records and the count still stored locally. A follow-up may have a last run without a recorded count. Pending review and archived describe review state. Edit schedules in Codex.
- **OpenCode** shows its run counter and latest outcome when available. **Pause** and **Resume** change the schedule via the OpenCode CLI. Re-enabling a schedule can allow future runs to consume tokens. If the change is unconfirmed, check OpenCode before retrying.
- **Other sources** opens ChatGPT tasks or locates Claude definitions in Finder. Check the current status in Claude. Deleted tasks can leave files behind.

[Data sources, privacy and limits](REFERENCE.md#automation-sources)

## Organize tasks

Open **Kanban → New task**, enter a title and press **⌘S**. [No session](guide/task.png) is the default. Plan personal tasks, add dates, comments and subtasks, drag cards between columns or switch to Timeline. The same sidebar button returns to the terminal.

![Four columns with standalone and linked cards](guide/kanban.png)

**Example.** Create “Review the checkout message” without a session. When you want a second opinion, add “The phone field is optional. Suggest a hint in ten words or fewer.” Link a registered pane, save and reopen the card. Choose **Send to agent** or **Add to queue**, then choose a topic. Linking or moving a card alone sends nothing.

The card moves to **In progress** when accepted and **In review** when a reply arrives. A dot on Kanban marks replies awaiting review. Right-click Kanban to choose a reply, or use **⌘J** after terminal alerts. Check the suggestion and move the card to **Done** yourself. A dedicated text receiver gets the title and description, up to 960 bytes combined including the separator. Comments and subtasks stay local.

[Queue order and cancellation](REFERENCE.md#task-delivery) · [Board at minimum width](guide/small.png)

## Connect an agent

1. Click the exact pane you want to register. Open **Collaboration** with **⇧⌘M** and check **Current terminal**.
2. Select **Add agent** or **Set up terminal**. Review the suggested name, topics and response instructions. Save the registration.
3. Open **How to connect the agent**. In a dedicated shell with the relevant CLI installed and authenticated, run one command below. The provider may charge for each turn.

| Client | Dedicated receiver |
| --- | --- |
| Codex | `telar answer codex` |
| Claude Code | `telar answer claude` |
| OpenCode | `telar answer opencode provider/model` using an ID from `opencode models` |

**Available** means the receiver is listening. Each request starts a fresh turn. Ctrl+C stops the receiver. To accept requests in a supported interactive Codex thread instead, start it with `telar codex`. That thread keeps its existing context.

![Pane 1 contacted API %1 twice and has two sample subagents](guide/agents.png)

**Agents contacted** groups outgoing requests from the selected pane. **Subagents created** lists child activity reported by client connectors. An agent's written instructions guide its replies. Configure actual permissions in the CLI.

[Connect two terminals](REFERENCE.md#two-terminals) · [Memory and permissions](SECURITY.md) · [Agent troubleshooting](REFERENCE.md#troubleshooting)

## Keyboard shortcuts

| Action | Keys |
| --- | --- |
| New session / new tab | **⌘N** / **⌘T** |
| Select a tab | **⌘1** through **⌘9** |
| Split right / below | **⌘D** / **⇧⌘D** |
| Next pane / swap panes | **⌘]** / **⇧⌘S** |
| Resize pane | **⌥⌘** + arrow key |
| Find a session or terminal line | **⌘K** |
| Next pending item | **⌘J** |
| Toggle sidebar / Collaboration | **⌘B** / **⇧⌘M** |
| Settings / save task | **⌘,** / **⌘S** |
| Leave Kanban or close a terminal pane with confirmation | **⌘W** |
| Quit the app while leaving tmux processes running | **⌘Q** |

At narrow widths, opening Kanban or Collaboration collapses the sidebar. Use **⌘B** or the sidebar icon to restore the full list and return focus to the terminal. After a Mac restart, Telarmux restores the layout and opens fresh shells on demand. [What survives a restart](REFERENCE.md#backup-and-recovery)
