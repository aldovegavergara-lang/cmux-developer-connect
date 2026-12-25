// OpenCode 2.3 sends "idle" for both interruption and success over OSC 7501.
// Supplement only a confirmed top-level success in a Telarmux terminal.
import { execFile } from "node:child_process"
import { homedir } from "node:os"
import { join } from "node:path"
import type { Plugin } from "@opencode/plugin/tui"

export default {
  id: "telarmux.status",
  setup(context) {
    const profile = process.env.TELARMUX_PROFILE
    if (!profile?.startsWith("telarmux-") || !process.stdout.isTTY ||
        !process.env.TMUX?.split(",")[0].endsWith("/" + profile)) return

    const active = new Set<string>()
    const children = new Set<string>()
    const helper = join(homedir(), ".local", "bin", "telar")
    // Serialize the small metadata writes, even for an immediate interruption.
    // No titles, prompts, reply text or shell expansion.
    let writes = Promise.resolve()
    const report = (agent_id: string, parent_agent_id?: string, status?: string) => {
      const body = JSON.stringify({ hook_event_name: status ? "SubagentStop" : "SubagentStart",
        agent_id, parent_agent_id, status, agent_type: "OpenCode" })
      writes = writes.then(() => new Promise<void>(resolve => {
        const child = execFile(helper, ["subagent"], { timeout: 2500 }, () => resolve())
        child.stdin?.on("error", () => {})
        child.stdin?.end(body)
      })).catch(() => {})
    }
    let pending: ReturnType<typeof setTimeout> | undefined
    const cancel = () => clearTimeout(pending)
    const finish = (id: string, status: string) => {
      if (children.delete(id)) report(id, undefined, status)
      cancel()
      active.delete(id)
    }
    const dispose = [
      context.data.on("session.execution.started", ({ data }) => {
        cancel()
        active.add(data.sessionID)
        const session = context.data.session.get(data.sessionID)
        if (session?.parentID && !children.has(data.sessionID)) {
          children.add(data.sessionID)
          report(data.sessionID, session.parentID)
        }
      }),
      context.data.on("session.execution.interrupted", ({ data }) => finish(data.sessionID, "interrupted")),
      context.data.on("session.execution.failed", ({ data }) => finish(data.sessionID, "failed")),
      context.data.on("session.execution.succeeded", ({ data }) => {
        const id = data.sessionID
        finish(id, "done")
        const session = context.data.session.get(id)
        if (!session || session.parentID || active.size) return
        // Let the built-in idle report settle first. A later turn cancels this.
        pending = setTimeout(() => {
          if (context.data.session.status(id) === "running") return
          process.stdout.write("\x1b]7501;state=done:app=opencode\x1b\\")
        }, 100)
      }),
    ]
    return () => {
      cancel()
      dispose.forEach(remove => remove())
    }
  },
} satisfies Plugin.Definition
