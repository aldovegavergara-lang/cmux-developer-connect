import SwiftUI

struct Conversation: Decodable, Equatable, Sendable {
  let tab: String, id: String, cwd: String, owner: String
  let client: Client
  let title: String?
  let updated: Int64, stamp: UInt64

  enum Client: String, Decodable, Sendable {
    case codex, claude, opencode
    var name: String {
      switch self {
      case .codex: "Codex"
      case .claude: "Claude Code"
      case .opencode: "OpenCode"
      }
    }
    var executable: String? {
      // Never execute a program from the saved record or the working directory.
      for dir in [home.path + "/.local/bin", home.path + "/.opencode/bin", "/opt/homebrew/bin", "/usr/local/bin"] {
        let path = dir + "/" + rawValue
        if FileManager.default.isExecutableFile(atPath: path) { return path }
      }
      return nil
    }
  }

  var arguments: [String] {
    switch client {
    case .codex: ["--no-daemon", "resume", id]
    case .claude: ["--resume", id]
    case .opencode: ["--session", id]
    }
  }
  func label(_ fallback: String) -> String {
    let name = title.flatMap(Pane.cleanTitle) ?? fallback
    let last = Date(timeIntervalSince1970: Double(updated) / 1000)
    return client.name + " · " + name + "\n" + L("Last activity") + " · "
      + last.formatted(date: .abbreviated, time: .shortened)
  }
  static func verified(_ tab: String? = nil) -> [Conversation] {
    let args = ["resume-list"] + (tab.map { [$0] } ?? [])
    guard let data = runData(helper, args),
      let records = try? JSONDecoder().decode([Conversation].self, from: data) else { return [] }
    return records.filter { $0.client.executable != nil }
  }
}

extension Pane {
  var shellPID: pid_t? { identity.split(separator: "-").dropFirst().first.flatMap { pid_t($0) } }
  var idleShell: Bool {
    active && !directCommand && foreground != nil && foreground == shellPID &&
      ["zsh","bash","sh","fish","dash","ksh","nu"].contains(command)
  }
}

extension Workspace {
  // Only a submit event, app start/wake or a recorded process exiting needs
  // a catalog read. Navigating tabs never starts a CLI.
  func loadConversations() {
    recoveryRevision &+= 1
    let revision = recoveryRevision
    Task {
      let (keys, records) = await Task.detached(priority: .utility) {
        let dir = root.appendingPathComponent("Recovery")
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return (Set(files), files.isEmpty ? [] : Conversation.verified())
      }.value
      guard revision == recoveryRevision else { return }
      recoveryTabs = keys.intersection(layout.tabs.map(\.id))
      let saved = Dictionary(records.filter { recoveryTabs.contains($0.tab) }.map { ($0.tab, $0) },
                             uniquingKeysWith: { _, last in last })
      if conversations != saved { conversations = saved }
      if !keys.isEmpty { refresh() }
    }
  }

  // Keep only the latest activity per foreground pane. A burst of events
  // across tabs should not start a helper and reload the catalog for each one.
  private func trackCodex(_ snapshot: [Pane]) {
    var events = [String: String]()
    for pane in snapshot where pane.active && pane.command == "codex" {
      guard let event = pane.codexEvent else { continue }
      events[pane.identity] = event
      if codexEvents[pane.identity] != event { pendingCodex[pane.identity] = pane }
    }
    codexEvents = events
    guard !pendingCodex.isEmpty, !capturingCodex else { return }
    capturingCodex = true
    Task {
      defer { capturingCodex = false }
      var changed = false
      while let (key, pane) = pendingCodex.first {
        pendingCodex.removeValue(forKey: key)
        guard codexEvents[key] == pane.codexEvent,
          layout.tabs.contains(where: { $0.id == pane.tab }) else { continue }
        let paths = await Task.detached(priority: .utility) { pane.codexRollouts() }.value
        guard !paths.isEmpty, codexEvents[key] == pane.codexEvent,
          layout.tabs.contains(where: { $0.id == pane.tab }) else { continue }
        // Only skip a known, verified root in the same pane. A different ID
        // in the same process (e.g. /new) must still reach the SQLite check.
        if paths.count == 1, let saved = conversations[pane.tab], saved.client == .codex,
          saved.owner == key, paths[0].hasSuffix("-" + saved.id + ".jsonl") { continue }
        guard let input = try? JSONEncoder().encode(paths) else { continue }
        let written = await Task.detached(priority: .utility) {
          runData(helper, ["capture-codex", pane.tab, key], input: input) != nil
        }.value
        if written { changed = true }
      }
      if changed { loadConversations() }
    }
  }

  func watchConversations(_ snapshot: [Pane]) {
    trackCodex(snapshot)
    guard !recoveryTabs.isEmpty || !jobWatches.isEmpty else { return }
    let live = Set(snapshot.compactMap { pane -> pid_t? in
      guard recoveryTabs.contains(pane.tab) else { return nil }
      if pane.directCommand { return pane.shellPID }
      guard let job = pane.foreground, job > 1, job != pane.shellPID else { return nil }
      return job
    })
    for (pid, source) in jobWatches where !live.contains(pid) {
      source.cancel()
      jobWatches[pid] = nil
    }
    for pid in live where jobWatches[pid] == nil {
      let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
      source.setEventHandler { [weak self] in
        guard let self else { return }
        jobWatches.removeValue(forKey: pid)?.cancel()
        loadConversations()
        refresh()
      }
      jobWatches[pid] = source
      source.resume()
    }
  }

  func resumable(_ tab: String) -> Conversation? {
    guard let item = conversations[tab], startingTab != tab else { return nil }
    // A split may still be running even when another pane has focus.
    let group = panes.filter { $0.tab == tab }
    if group.isEmpty { return tab == active ? nil : item }
    guard let pane = group.first(where: \.active), pane.idleShell,
      !group.contains(where: { $0.identity == item.owner && $0.identity != pane.identity }),
      !group.contains(where: { $0.command.lowercased() == item.client.rawValue })
    else { return nil }
    return item
  }

  func canResume(_ space: Space) -> Bool {
    space.tabs.contains { resumable($0.id) != nil }
  }

  // The only launch path. Recheck the attached client, pane and history after
  // the click. Use a new zoomed pane so an unfinished shell line stays intact.
  func resumeConversation(_ item: Conversation) {
    guard active == item.tab, !showingBoard, !finding, naming == nil, startingTab == nil,
      resumable(active) == item, let target = pane, let tty = client else { return }
    startingTab = active
    Task {
      defer { startingTab = nil }
      let verified = await Task.detached(priority: .userInitiated) {
        Conversation.verified(item.tab).first
      }.value
      guard active == item.tab, client == tty, !showingBoard, !finding, naming == nil else { return }
      guard let fresh = verified, fresh.id == item.id, fresh.stamp == item.stamp,
        fresh.client == item.client, fresh.cwd == item.cwd, let exe = item.client.executable,
        let live = Pane.list(connectedTo: tty).first, live.tab == active,
        live.identity == target.identity, live.idleShell,
        !Pane.list().contains(where: { $0.tab == item.tab && $0.command.lowercased() == item.client.rawValue })
      else {
        error = L("Resume unavailable")
        loadConversations()
        refresh()
        return
      }
      // tmux expands formats in -c even for argv-based spawns.
      let path = item.cwd.replacingOccurrences(of: "#", with: "##")
      guard let spawned = tm(["split-window", "-h", "-f", "-t", live.id, "-c", path,
        "-P", "-F", "#{pane_id}", "--", exe] + item.arguments), spawned.hasPrefix("%")
      else { error = L("Resume unavailable"); return }
      tm(["resize-pane", "-Z", "-t", spawned])
      newShell = false
      focus()
      let revision = nextPaneRevision()
      publishPanes(Pane.list(), revision: revision)
      // The child can still be between fork and exec in the first snapshot.
      try? await Task.sleep(for: .milliseconds(160))
      refresh()
    }
  }
}

struct ResumeButton: View {
  let w: Workspace
  let item: Conversation
  var body: some View {
    let label = item.label(w.currentSpace?.name ?? L("Terminal"))
    Button { w.resumeConversation(item) } label: {
      Label(L("Resume"), systemImage: "arrow.clockwise")
        .font(.callout.weight(.medium)).padding(.horizontal, 9).frame(height: 25)
        .background(Color.orange.opacity(0.13), in: RoundedRectangle(cornerRadius: 7))
    }.buttonStyle(.plain).foregroundStyle(.orange).help(label)
      .accessibilityHint(Text(verbatim: label))
  }
}

// Read only file names from the foreground Codex process on a lifecycle
// transition. Never follow children to a daemon shared by other terminals.
extension Pane {
  var codexEvent: String? { foreground.map { String($0) + ":" + event } }

  func codexRollouts() -> [String] {
    guard command == "codex", let pid = foreground, pid > 1 else { return [] }
    var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: 512)
    let stride = MemoryLayout<proc_fdinfo>.stride
    let capacity = Int32(stride * fds.count)
    let bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, capacity)
    guard bytes > 0, bytes < capacity else { return [] }
    var paths = Set<String>()
    let prefix = home.appendingPathComponent(".codex/sessions").path + "/"
    for fd in fds.prefix(Int(bytes) / stride) where fd.proc_fdtype == PROX_FDTYPE_VNODE {
      var info = vnode_fdinfowithpath()
      let size = Int32(MemoryLayout.size(ofValue: info))
      guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, size) == size else { continue }
      let path = withUnsafeBytes(of: &info.pvip.vip_path) {
        String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self)
      }
      if path.hasPrefix(prefix), path.hasSuffix(".jsonl"), path.contains("/rollout-") { paths.insert(path) }
    }
    return paths.sorted()
  }
}
