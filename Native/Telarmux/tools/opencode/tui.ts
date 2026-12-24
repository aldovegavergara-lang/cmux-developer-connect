// OpenCode 2.3 sends "idle" for both interruption and success over OSC 7501.
// Supplement only a confirmed top-level success in a Telarmux terminal.
import type { Plugin } from "@opencode/plugin/tui"

export default {
  id: "telarmux.status",
  setup(context) {
    const profile = process.env.TELARMUX_PROFILE
    if (!profile?.startsWith("telarmux-") || !process.stdout.isTTY ||
        !process.env.TMUX?.split(",")[0].endsWith("/" + profile)) return

    const active = new Set<string>()
    let pending: ReturnType<typeof setTimeout> | undefined
    const cancel = () => clearTimeout(pending)
    const finish = (id: string) => {
      cancel()
      active.delete(id)
    }
    const dispose = [
      context.data.on("session.execution.started", ({ data }) => {
        cancel()
        active.add(data.sessionID)
      }),
      context.data.on("session.execution.interrupted", ({ data }) => finish(data.sessionID)),
      context.data.on("session.execution.failed", ({ data }) => finish(data.sessionID)),
      context.data.on("session.execution.succeeded", ({ data }) => {
        const id = data.sessionID
        finish(id)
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
