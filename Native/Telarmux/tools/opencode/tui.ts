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
    type Lookup = { timer?: ReturnType<typeof setTimeout>, status?: string }
    const lookups = new Map<string, Lookup>()
    const children = new Set<string>()
    const helper = join(homedir(), ".local", "bin", "telar")
    // Serialize the small metadata writes, even for an immediate interruption.
    // No titles, prompts, reply text or shell expansion.
    let writes = Promise.resolve()
    const report = (agent_id: string, parent_agent_id?: string, status?: string, label = "OpenCode") => {
      const body = JSON.stringify({ hook_event_name: status ? "SubagentStop" : "SubagentStart",
        agent_id, parent_agent_id, status, agent_type: label })
      writes = writes.then(() => new Promise<void>(resolve => {
        const child = execFile(helper, ["subagent"], { timeout: 2500 }, () => resolve())
        child.stdin?.on("error", () => {})
        child.stdin?.end(body)
      })).catch(() => {})
    }
    const remember = (id: string, cwd: string) => {
      // A service may deliver events for other sessions. Only bind the visible root.
      const route = context.ui?.router?.current()
      if (route?.type !== "session" || route.sessionID !== id || !cwd) return
      const body = JSON.stringify({ hook_event_name: "UserPromptSubmit", session_id: id, cwd })
      writes = writes.then(() => new Promise<void>(resolve => {
        const child = execFile(helper, ["remember-session", "opencode"], { timeout: 2500 }, () => resolve())
        child.stdin?.on("error", () => {})
        child.stdin?.end(body)
      })).catch(() => {})
    }
    // The execution event can precede the session cache. Retry only that
    // missing record, retaining even a stop that arrived in the meantime.
    const identify = (id: string, lookup: Lookup, step = 0) => {
      const session = context.data.session.get(id)
      const delay = [50, 150, 500][step]
      if (!session && delay !== undefined) {
        lookup.timer = setTimeout(() => identify(id, lookup, step + 1), delay)
        return
      }
      lookups.delete(id)
      if (!session) return
      if (!session.parentID) {
        remember(id, session.location?.directory)
        return
      }
      const name = typeof session.agent === "string" && /^[a-zA-Z0-9_:-]{1,64}$/.test(session.agent)
        ? session.agent : "OpenCode"
      report(id, session.parentID, undefined, name)
      if (lookup.status) report(id, undefined, lookup.status)
      else children.add(id)
    }
    let pending: ReturnType<typeof setTimeout> | undefined
    const cancel = () => clearTimeout(pending)
    const finish = (id: string, status: string) => {
      const lookup = lookups.get(id)
      if (lookup) {
        lookup.status = status
        if (context.data.session.get(id)) {
          clearTimeout(lookup.timer)
          identify(id, lookup)
        }
      }
      if (children.delete(id)) report(id, undefined, status)
      cancel()
      active.delete(id)
    }
    const dispose = [
      context.data.on("session.execution.started", ({ data }) => {
        cancel()
        active.add(data.sessionID)
        const id = data.sessionID
        if (children.has(id)) return
        clearTimeout(lookups.get(id)?.timer)
        const lookup: Lookup = {}
        lookups.set(id, lookup)
        identify(id, lookup)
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
      for (const lookup of lookups.values()) clearTimeout(lookup.timer)
      lookups.clear()
      dispose.forEach(remove => remove())
    }
  },
} satisfies Plugin.Definition
