import AppKit
import GhosttyKit

let resources = Bundle.main.resourceURL!
let bin = Bundle.main.executableURL!.deletingLastPathComponent()
let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"]!)
let root = home.appendingPathComponent("Library/Application Support/Telarmux")
let socketName =
  "telarmux-" + (Bundle.main.object(forInfoDictionaryKey: "Profile") as? String ?? "local")
let mux = bin.appendingPathComponent("tmux").path
let helper = bin.appendingPathComponent("telar").path
func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

@discardableResult func run(_ exe: String, _ args: [String]) -> String? {
  runData(exe, args).map { String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .newlines) }
}
func runData(_ exe: String, _ args: [String], input: Data? = nil) -> Data? {
  let p = Process()
  let pipe = Pipe()
  let done = DispatchSemaphore(value: 0)
  p.executableURL = URL(fileURLWithPath: exe)
  p.arguments = args
  p.currentDirectoryURL = home
  let channel = input.map { _ in Pipe() }
  if let channel { p.standardInput = channel } else { p.standardInput = FileHandle.nullDevice }
  p.standardError = FileHandle.nullDevice
  p.standardOutput = pipe
  p.terminationHandler = { _ in done.signal() }
  do {
    try p.run()
    if let input, let writer = channel?.fileHandleForWriting {
      defer { try? writer.close() }
      _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
      try writer.write(contentsOf: input)
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    done.wait()
    guard p.terminationStatus == 0 else { return nil }
    return data
  } catch { return nil }
}
@discardableResult func tm(_ args: [String]) -> String? {
  tmData(args).map { String(decoding: $0, as: UTF8.self).trimmingCharacters(in: .newlines) }
}
func tmData(_ args: [String]) -> Data? {
  runData(mux, ["-L", socketName, "-f", resources.appendingPathComponent("tmux.conf").path] + args)
}
func uid() -> String { "t" + UUID().uuidString.lowercased() }
struct Tab: Codable, Identifiable, Equatable {
  var id = uid()
  var name: String
  var pinnedName: Bool?

  var hasAlias: Bool {
    // Older layouts stored only the label. Preserve existing user aliases.
    let number = name.dropFirst("Terminal ".count)
    let generated = name == "Terminal" ||
      (name.hasPrefix("Terminal ") && !number.isEmpty && number.allSatisfy(\.isNumber))
    return pinnedName ?? !generated
  }
  func title(_ cli: String?) -> String {
    hasAlias ? name : cli ?? name
  }
}
struct Space: Codable, Identifiable {
  var id = uid()
  var name: String
  var tabs = [Tab(name: "Terminal")]
  var selected: String?
  var visibleTab: String? { tabs.first { $0.id == selected }?.id ?? tabs.first?.id }
}
struct Group: Codable, Identifiable {
  var id = uid()
  var name: String
  var folded = false
  var spaces = [Space(name: "Terminal")]
}
struct Layout: Codable {
  var groups = [Group(name: L("Local"))]
  var current = ""
  var size = 14
  var light = false  // Keep the 1.0.0–1.0.2 appearance on upgrade and downgrade.
  var alertsEnabled: Bool?
  var reviewed: [String: String]?
  var themeID: String?
  var theme: Theme {
    Theme.all.first { $0.id == themeID } ?? (light ? .daylight : .graphite)
  }
  var cursor = "bar"
  var tabs: [Tab] { groups.flatMap(\.spaces).flatMap(\.tabs) }
  var location: (Int, Int, Int)? {
    for (i, g) in groups.enumerated() {
      for (j, s) in g.spaces.enumerated() {
        if let k = s.tabs.firstIndex(where: { $0.id == current }) { return (i, j, k) }
      }
    }
    return nil
  }
}
struct Hit: Identifiable, Sendable {
  var id: String { "\(tab)/\(pane)/\(line)" }
  let tab: String, name: String, pane: String, text: String, line: Int
}
struct Pane: Sendable, Equatable {
  let tab: String, id: String, command: String, active: Bool, identity: String, event: String
  let title: String?
  let foreground: pid_t?
  var directCommand = false
  // pane_pid is normally the shell. A foreground process group changes even
  // when the user restarts the same CLI without changing terminals.
  private static func job(_ shell: Substring) -> pid_t? {
    guard let pid = pid_t(shell), pid > 0 else { return nil }
    var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    guard sysctl(&query, 4, &info, &size, nil, 0) == 0, size > 0,
      info.kp_eproc.e_tpgid > 0 else { return nil }
    return info.kp_eproc.e_tpgid
  }
  struct Target: Equatable {
    let tab: String, identity: String, command: String
    let job: pid_t
  }
  var target: Target? {
    guard active, let foreground else { return nil }
    return Target(tab: tab, identity: identity, command: command, job: foreground)
  }
  // Keep untrusted titles out of the tab-separated field delimiters.
  static let titleFormat = "#{s|[\r\n\t]| |:pane_title}"
  // Match tmux's local hostname directly. Foundation may block on reverse DNS
  // and stall both the background pane scan and the main-thread title callback.
  private static let host: String = {
    var bytes = [CChar](repeating: 0, count: Int(MAXHOSTNAMELEN) + 1)
    guard gethostname(&bytes, bytes.count - 1) == 0 else { return "" }
    return bytes.withUnsafeBufferPointer { String(cString: $0.baseAddress!).lowercased() }
  }()
  static func cleanTitle(_ raw: String) -> String? {
    let text = String(String.UnicodeScalarView(raw.unicodeScalars.prefix(512).filter {
      !$0.properties.isBidiControl && !CharacterSet.controlCharacters.contains($0)
    })).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    let normalized = text.lowercased()
    let shortHost = host.prefix { $0 != "." }
    return text.isEmpty || normalized == host || normalized == shortHost ? nil : text
  }
  static func list(connectedTo tty: String? = nil, inspectJobs: Bool = true) -> [Pane] {
    let fmt =
      "#{session_name}\t#{pane_id}\t#{pane_current_command}\t#{window_active}#{pane_active}#{?pane_start_command,1,0}\t#{pid}-#{pane_pid}\t#{@telar-event}\t\(titleFormat)"
    // list-panes has an active pane for *every* session. While registering,
    // resolve the terminal actually attached to this window instead.
    let args = tty.map { ["list-clients", "-f", "#{==:#{client_tty}," + $0 + "}", "-F", fmt] }
      ?? ["list-panes", "-a", "-F", fmt]
    return (tm(args) ?? "").split(separator: "\n").compactMap { row in
      let f = row.components(separatedBy: "\t")
      guard f.count == 7 else { return nil }
      return Pane(
        tab: f[0], id: f[1], command: f[2], active: f[3].hasPrefix("11"),
        identity: f[4] + "-" + f[1].dropFirst(), event: f[5], title: cleanTitle(f[6]),
        foreground: inspectJobs && f[3].hasPrefix("11") ? f[4].split(separator: "-").last.flatMap(job) : nil,
        directCommand: f[3].hasSuffix("1"))
    }
  }
  static func titles(in panes: [Pane]) -> [String: String] {
    var result = [String: String]()
    for pane in panes where pane.active { result[pane.tab] = pane.title }
    return result
  }
}
func search(_ layout: Layout, _ query: String) -> [Hit] {
  guard !Task.isCancelled else { return [] }
  let panes = Pane.list(inspectJobs: false)
  let activeTitles = Pane.titles(in: panes)
  var titles = [String: String]()
  var hits = [Hit]()
  for group in layout.groups {
    for s in group.spaces {
      for tab in s.tabs {
        let name = [group.name, s.name, tab.title(activeTitles[tab.id])].joined(separator: "  ›  ")
        titles[tab.id] = name
        if query.isEmpty || name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
          hits.append(Hit(tab: tab.id, name: name, pane: "", text: "", line: 0))
        }
      }
    }
  }
  if query.isEmpty || Task.isCancelled { return hits }
  let panels = panes.filter { titles[$0.tab] != nil }
  // One subprocess per small batch. A fresh delimiter separates untrusted terminal output.
  for start in stride(from: 0, to: panels.count, by: 16) {
    if Task.isCancelled || hits.count >= 120 { break }
    let mark = uid()
    var args = [String]()
    let batch = panels[start..<min(start + 16, panels.count)]
    for p in batch {
      args += [
        "capture-pane", "-p", "-S", "-5000", "-t", p.id, ";", "display-message", "-p", mark, ";",
      ]
    }
    guard let data = tmData(Array(args.dropLast())), !Task.isCancelled else { continue }
    // Validate all pane boundaries before attributing any output. Keep the batch
    // as bytes and only decode panes until the search result limit is reached.
    let separator = Data((mark + "\n").utf8)
    var ranges = [Range<Int>]()
    var cursor = data.startIndex
    for _ in batch {
      guard let cut = data.range(of: separator, in: cursor..<data.endIndex) else { break }
      ranges.append(cursor..<cut.lowerBound)
      cursor = cut.upperBound
    }
    guard ranges.count == batch.count, cursor == data.endIndex else { continue }
    for (p, bytes) in zip(batch, ranges) {
      if Task.isCancelled || hits.count >= 120 { break }
      let buffer = String(decoding: data[bytes], as: UTF8.self) as NSString
      var end = buffer.length
      var offset = 0
      while end > 0 && hits.count < 120 && !Task.isCancelled {
        let found = buffer.range(
          of: query, options: [.backwards, .caseInsensitive, .diacriticInsensitive],
          range: NSRange(location: 0, length: end))
        if found.location == NSNotFound || found.length == 0 { break }
        var begin = 0
        var finish = 0
        buffer.getLineStart(&begin, end: nil, contentsEnd: &finish, for: found)
        let suffix = buffer.substring(with: NSRange(location: begin, length: end - begin))
        offset += suffix.utf8.reduce(0) { $0 + ($1 == 10 ? 1 : 0) }
        let line = buffer.substring(with: NSRange(location: begin, length: finish - begin))
        hits.append(
          Hit(
            tab: p.tab, name: titles[p.tab]!, pane: p.id, text: String(line.prefix(320)),
            line: offset))
        end = begin
      }
    }
  }
  return hits
}
struct Agent: Decodable, Identifiable, Equatable {
  let generation: Int
  let id: String, name: String, cap: String, limits: String, state: String, last: String
}
enum NameTarget: Hashable {
  case newGroup, newSession(String), group(String), space(String), tab(String)

  var icon: String {
    switch self {
    case .newGroup, .group: "folder"
    default: "terminal"
    }
  }
  var title: String {
    switch self {
    case .newGroup: L("New group")
    case .newSession: L("New session")
    default: L("Rename")
    }
  }
}

@MainActor final class Workspace: ObservableObject {
  static let shared = Workspace()
  @Published var layout = Layout()
  @Published private(set) var naming: NameTarget?
  @Published var finding = false { didSet { if finding { naming = nil } } }
  var lastAttention: String?
  @Published private(set) var automations = false
  @Published var drawer = false {
    didSet {
      if drawer { automations = false }
      if drawer && showingBoard { focus() }
    }
  }
  func toggleAutomations() {
    if !automations {
      guard board.draft == nil && !board.saving else { return }
      drawer = false
      settings = false
      focus()
    }
    automations.toggle()
    terminal.window?.makeFirstResponder(terminal)
  }
  @Published private(set) var showingBoard = false
  let board = TaskBoard()
  let activity = ActivityFeed()
  @Published var narrow = false
  var compactSidebar: Bool { narrow && (drawer || automations || showingBoard) && naming == nil }

  func toggleSidebar() {
    if compactSidebar {
      automations = false
      drawer = false
      focus()
      side = true
    } else {
      side.toggle()
    }
  }

  func toggleDirectory() {
    drawer.toggle()
    if !drawer && !finding && naming == nil { terminal.window?.makeFirstResponder(terminal) }
  }
  func openBoard() {
    automations = false
    finding = false
    drawer = false
    naming = nil
    terminal.window?.makeFirstResponder(nil)
    terminal.covered = true
    showingBoard = true
    refresh()
  }
  @Published var side = true { didSet { if !side { naming = nil } } }
  @Published var settings = false
  @Published var alertsDenied = false
  @Published var agents = [Agent]()
  @Published var panes = [Pane]()
  @Published private(set) var cliTitles = [String: String]()
  private var titleRevision = 0
  func receiveTitle(_ message: String) {
    // The attached tmux client includes the tab ID, even during rapid switches.
    guard let separator = message.firstIndex(of: ":"), message[..<separator] == active else { return }
    let title = Pane.cleanTitle(String(message[message.index(after: separator)...]))
    titleRevision &+= 1
    if cliTitles[active] != title {
      cliTitles[active] = title
      if resumable(active) != nil { refresh() }
    }
  }
  var pane: Pane? { panes.first { $0.tab == active && $0.active } }
  func reveal(_ p: Pane) {
    guard layout.tabs.contains(where: { $0.id == p.tab }) else { return }
    select(p.tab)
    if active == p.tab,
      Pane.list().contains(where: { $0.identity == p.identity && $0.tab == p.tab })
    {
      tm(["select-window", "-t", p.id, ";", "select-pane", "-t", p.id])
      refresh()
    }
  }
  // Use only local labels here. This also appears on the lock screen.
  func label(_ p: Pane) -> String {
    for g in layout.groups {
      for s in g.spaces {
        if let t = s.tabs.first(where: { $0.id == p.tab }) {
          var parts = [s.name]
          if (s.tabs.count > 1 || t.hasAlias) && t.name != s.name { parts.append(t.name) }
          let siblings = panes.filter { $0.tab == p.tab }
          if siblings.count > 1, let index = siblings.firstIndex(where: { $0.identity == p.identity }) {
            parts.append(L("Pane") + " " + String(index + 1))
          }
          return parts.joined(separator: " · ")
        }
      }
    }
    return L("Terminal")
  }
  @Published var error = ""
  let file = root.appendingPathComponent("layout.json")
  let terminal = Terminal.shared
  // Resolve only this window's tty. A second attached client can have a
  // different target even if both share a server.
  var client: String? {
    guard let surface = terminal.surface else { return nil }
    let name = ghostty_surface_tty_name(surface)
    defer { ghostty_string_free(name) }
    guard let ptr = name.ptr, name.len > 0 else { return nil }
    return String(data: Data(bytes: ptr, count: Int(name.len)), encoding: .utf8)
  }
  var active: String { layout.current }
  var currentSpace: Space? {
    guard let (g, s, _) = layout.location else { return nil }
    return layout.groups[g].spaces[s]
  }
  func store() {
    do { try JSONEncoder().encode(layout).write(to: file, options: .atomic) } catch {
      self.error = error.localizedDescription
    }
  }
  func chooseTheme(_ theme: Theme) {
    guard theme.id != layout.theme.id else { return }
    layout.themeID = theme.id
    layout.light = theme.light
    appearance()
    applyPaneColors()
  }
  private func applyPaneColors() {
    let t = layout.theme
    // Only the dedicated Telarmux server. Per-window user overrides still win.
    if tm(["set-option", "-gw", "pane-active-border-style", "fg=#\(t.hex(t.highlight))", ";",
           "set-option", "-gw", "pane-border-style", "fg=#\(t.hex(t.selection))", ";",
           "set-option", "-gw", "mode-style", "fg=#\(t.hex(t.foreground)),bg=#\(t.hex(t.selection))"]) == nil {
      error = L("Unavailable")
    }
  }
  func appearance() {
    layout.size = max(9, min(34, layout.size))
    if !["bar", "block", "underline"].contains(layout.cursor) { layout.cursor = "bar" }
    guard terminal.update(terminalConfig, light: layout.theme.light) else {
      error = L("Unavailable")
      return
    }
    NSApp.appearance = NSAppearance(named: layout.theme.light ? .aqua : .darkAqua)
    store()
  }
  var terminalConfig: String {
    """
      term = xterm-256color
      shell-integration = none
      \(layout.theme.terminalColors)
      cursor-style = \(layout.cursor)
      cursor-style-blink = false
      font-size = \(layout.size)
      window-padding-x = 12
      window-padding-y = 10
      scrollback-limit = 1048576
      title-report = false
      clipboard-read = deny
      clipboard-write = deny
      copy-on-select = false
      """
  }
  func load() throws {
    try FileManager.default.createDirectory(
      at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let info = try FileManager.default.attributesOfItem(atPath: root.path)
    guard info[.type] as? FileAttributeType == .typeDirectory,
      (info[.ownerAccountID] as? NSNumber)?.uint32Value == geteuid()
    else { throw CocoaError(.fileReadNoPermission) }
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
    if FileManager.default.fileExists(atPath: file.path) {
      guard
        try FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType
          == .typeRegular
      else { throw CocoaError(.fileReadNoPermission) }
      layout = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: file))
    }
    var seen = Set<String>()
    let ids =
      layout.groups.map(\.id) + layout.groups.flatMap(\.spaces).map(\.id) + layout.tabs.map(\.id)
    guard
      ids.allSatisfy({
        $0.first == "t" && UUID(uuidString: String($0.dropFirst())) != nil
          && seen.insert($0).inserted
      })
    else { throw CocoaError(.fileReadCorruptFile) }
    for g in layout.groups.indices { layout.groups[g].spaces.removeAll { $0.tabs.isEmpty } }
    if layout.tabs.isEmpty { layout.groups.append(Group(name: L("Local"))) }
    if layout.location == nil { layout.current = layout.tabs[0].id }
    if let (g, j, _) = layout.location {
      let current = layout.current
      layout.groups[g].spaces[j].selected = current
    }
    appearance()
  }
  func ensure(_ id: String) -> Bool {
    guard id.first == "t", UUID(uuidString: String(id.dropFirst())) != nil else { return false }
    return tm(["has-session", "-t", "=" + id]) != nil
      || tm(["new-session", "-d", "-s", id, "-c", home.path]) != nil
  }
  @Published var conversations = [String: Conversation]()
  @Published var startingTab: String?
  var codexEvents = [String: String]()
  var pendingCodex = [String: Pane]()
  var capturingCodex = false
  var recoveryTabs = Set<String>()
  var recoveryRevision = 0
  var jobWatches = [pid_t: DispatchSourceProcess]()
  @Published var newShell = false
  private var serverWatch: DispatchSourceProcess?
  private var attachedPID: pid_t?
  private var explicitClose: String?
  private var lastRecovery: TimeInterval = -.infinity

  func stopWatching() {
    serverWatch?.cancel()
    serverWatch = nil
    attachedPID = nil
  }
  private func watchServer() {
    stopWatching()
    guard let raw = tm(["display-message", "-p", "-t", "=" + active, "#{pid}"]),
      let pid = pid_t(raw), pid > 1 else { return }
    attachedPID = pid
    let watch = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
    watch.setEventHandler { [weak self] in
      guard let self, attachedPID == pid else { return }
      recoverServer()
    }
    serverWatch = watch
    watch.resume()
  }
  func didWake() {
    loadConversations()
    if let pid = attachedPID, kill(pid, 0) != 0 && errno == ESRCH {
      recoverServer()
    } else {
      terminal.wake()
      refresh(members: true)
      board.refreshReviews()
      activity.changed()
    }
  }
  private func recoverServer() {
    stopWatching()
    terminal.stop()
    if explicitClose == active {
      explicitClose = nil
      removeTab(active)
      return
    }
    // A dead server has lost its processes, not the user's saved workspace.
    // Bound automatic retries if the user's shell itself cannot start.
    let now = ProcessInfo.processInfo.systemUptime
    guard now - lastRecovery > 3 else { error = L("Unavailable"); return }
    lastRecovery = now
    newShell = true
    attach()
  }
  func attach() {
    guard ensure(active) else {
      error = L("Unavailable")
      return
    }
    applyPaneColors()
    tm(["set-option", "-g", "set-titles-string", "#{session_name}:" + Pane.titleFormat,
        ";", "set-option", "-g", "set-titles", "on"])
    watchServer()
    terminal.closed = { [weak self] in
      guard let self, terminal.surface != nil else { return }
      if tm(["list-sessions"]) == nil {
        recoverServer()
      } else {
        terminal.stop()
        stopWatching()
        explicitClose = nil
        if tm(["has-session", "-t", "=" + active]) == nil { removeTab(active) } else { attach() }
      }
    }
    terminal.changed = { [weak self] in if self?.drawer == true || self?.recoveryTabs.isEmpty == false { self?.refresh() } }
    guard terminal.start(
      "/usr/bin/env TERM=xterm-256color " + quote(mux) + " -L " + quote(socketName)
        + " attach-session -t " + quote("=" + active), config: terminalConfig)
    else {
      error = L("Unavailable")
      return
    }
    terminal.setScheme(light: layout.theme.light)
    focus()
    refresh(members: true)
  }
  func newSession() {
    if let (g, _, _) = layout.location { beginName(.newSession(layout.groups[g].id)) }
  }
  func beginName(_ target: NameTarget) {
    automations = false
    if showingBoard { focus() }
    finding = false
    settings = false
    switch target {
    case .tab: break
    default: side = true
    }
    naming = target
  }
  func cancelName(_ target: NameTarget) {
    if naming == target { naming = nil }
  }
  func finishName(_ target: NameTarget, _ value: String) {
    guard naming == target else { return }
    let name = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
    guard !name.isEmpty else { return }
    naming = nil
    switch target {
    case .newGroup:
      addGroup(name)
      return
    case .newSession(let id):
      guard let i = layout.groups.firstIndex(where: { $0.id == id }) else { return }
      addSpace(i, name)
      return
    case .group(let id):
      guard let i = layout.groups.firstIndex(where: { $0.id == id }) else { return }
      layout.groups[i].name = name
    case .space(let id):
      for i in layout.groups.indices {
        if let j = layout.groups[i].spaces.firstIndex(where: { $0.id == id }) {
          layout.groups[i].spaces[j].name = name
          break
        }
      }
    case .tab(let id):
      guard let (i, j, _) = layout.location,
        let k = layout.groups[i].spaces[j].tabs.firstIndex(where: { $0.id == id })
      else { return }
      layout.groups[i].spaces[j].tabs[k].name = name
      layout.groups[i].spaces[j].tabs[k].pinnedName = true
    }
    store()
    focus()
  }
  func followCLI(_ id: String) {
    guard let (g, s, _) = layout.location,
      let k = layout.groups[g].spaces[s].tabs.firstIndex(where: { $0.id == id })
    else { return }
    layout.groups[g].spaces[s].tabs[k].name = k == 0 ? "Terminal" : "Terminal \(k + 1)"
    layout.groups[g].spaces[s].tabs[k].pinnedName = nil
    store()
    focus()
    refresh()
  }
  func dismissSearch() {
    finding = false
    if showingBoard { terminal.window?.makeFirstResponder(nil) }
    else { terminal.window?.makeFirstResponder(terminal) }
  }
  func focus() {
    if showingBoard {
      showingBoard = false
      terminal.covered = false
    }
    naming = nil
    finding = false
    terminal.window?.makeFirstResponder(terminal)
  }
  func select(_ id: String) {
    guard layout.tabs.contains(where: { $0.id == id }), ensure(id) else {
      error = L("Unavailable")
      return
    }
    if terminal.surface != nil {
      guard let client, !client.isEmpty, tm(["switch-client", "-c", client, "-t", "=" + id]) != nil
      else {
        error = L("Unavailable")
        return
      }
    }
    layout.current = id
    if let (g, j, _) = layout.location {
      layout.groups[g].folded = false
      layout.groups[g].spaces[j].selected = id
    }
    store()
    if terminal.surface == nil {
      attach()
    } else {
      focus()
      refresh()
    }
  }
  func addGroup(_ name: String) {
    let group = Group(name: name)
    layout.groups.append(group)
    select(group.spaces[0].tabs[0].id)
  }
  func addSpace(_ i: Int, _ name: String) {
    let space = Space(name: name)
    layout.groups[i].spaces.insert(space, at: 0)
    select(space.tabs[0].id)
  }
  func addTab() {
    guard let (g, s, _) = layout.location else { return }
    let t = Tab(name: "Terminal \(layout.groups[g].spaces[s].tabs.count+1)")
    layout.groups[g].spaces[s].tabs.append(t)
    select(t.id)
  }
  func removeTab(_ id: String) {
    if layout.tabs.count == 1 { addTab() }
    if active == id, let (g, j, k) = layout.location {
      let tabs = layout.groups[g].spaces[j].tabs
      let local = tabs.indices.contains(k + 1) ? tabs[k + 1].id : k > 0 ? tabs[k - 1].id : nil
      if let next = local ?? layout.groups[g].spaces.first(where: {
        $0.id != layout.groups[g].spaces[j].id
      })?.visibleTab ?? layout.tabs.first(where: { $0.id != id })?.id {
        select(next)
      }
    }
    guard active != id else { return }
    for g in layout.groups.indices {
      for s in layout.groups[g].spaces.indices {
        layout.groups[g].spaces[s].tabs.removeAll { $0.id == id }
        if layout.groups[g].spaces[s].selected == id {
          let next = layout.groups[g].spaces[s].tabs.first?.id
          layout.groups[g].spaces[s].selected = next
        }
      }
      layout.groups[g].spaces.removeAll { $0.tabs.isEmpty }
    }
    store()
    conversations[id] = nil
    recoveryTabs.remove(id)
    if id.hasPrefix("t"), UUID(uuidString: String(id.dropFirst())) != nil {
      try? FileManager.default.removeItem(at: root.appendingPathComponent("Recovery/" + id))
    }
    tm(["kill-session", "-t", "=" + id])
    refresh()
  }
  func moveSpace(_ id: String, _ target: Int, _ before: String? = nil) {
    guard id != before else { return }
    for i in layout.groups.indices {
      if let j = layout.groups[i].spaces.firstIndex(where: { $0.id == id }) {
        let value = layout.groups[i].spaces.remove(at: j)
        let pos =
          layout.groups[target].spaces.firstIndex { $0.id == before }
          ?? layout.groups[target].spaces.count
        layout.groups[target].spaces.insert(value, at: pos)
        layout.groups[target].folded = false
        store()
        return
      }
    }
  }
  func closePane(_ target: Pane) {
    guard target.tab == active, target.active,
      Pane.list().contains(where: {
        $0.active && $0.tab == active && $0.identity == target.identity
      })
    else {
      error = L("Changed")
      return
    }
    if Pane.list().filter({ $0.tab == active }).count == 1 { explicitClose = active }
    if tm(["kill-pane", "-t", target.id]) == nil {
      explicitClose = nil
      error = L("Unavailable")
    }
    focus()
    refresh()
  }
  func resize(_ dir: String) {
    if tm(["resize-pane", "-t", active + ":", dir, "4"]) == nil { error = L("Unavailable") }
    focus()
  }
  func command(_ args: [String]) {
    if tm([args[0], "-t", active + ":"] + args.dropFirst()) == nil { error = L("Unavailable") }
    focus()
    refresh()
  }
  // Most panes have not moved since the search. Check the expected row
  // first, then expand outward, preferring the older row on a tie.
  static func closestLine(_ lines: [Substring], _ hit: Hit) -> Int? {
    guard !lines.isEmpty else { return nil }
    let expected = max(0, min(lines.count - 1, lines.count - hit.line))
    func matches(_ i: Int) -> Bool { lines[i].prefix(320) == hit.text[...] }
    if matches(expected) { return expected }
    for distance in 1..<lines.count {
      let older = expected - distance
      let newer = expected + distance
      if older >= 0 && matches(older) { return older }
      if newer < lines.count && matches(newer) { return newer }
    }
    return nil
  }
  func jump(_ hit: Hit) {
    select(hit.tab)
    guard active == hit.tab, !hit.pane.isEmpty,
      Pane.list().contains(where: { $0.id == hit.pane && $0.tab == active })
    else { return }
    let p = hit.pane
    guard
      let raw = tm([
        "capture-pane", "-p", "-S", "-5000", "-t", p, ";", "display-message", "-p", "END",
      ])
    else { return }
    let content = raw.dropLast(4)
    let lines = content.split(separator: "\n", omittingEmptySubsequences: false)
    guard let index = Self.closestLine(lines, hit)
    else {
      error = L("Changed")
      return
    }
    tm([
      "select-window", "-t", p, ";", "select-pane", "-t", p, ";", "copy-mode", "-t", p, ";",
      "send-keys", "-X", "-t", p, "history-bottom",
    ])
    if index + 1 < lines.count {
      tm(["send-keys", "-X", "-N", String(lines.count - 1 - index), "-t", p, "cursor-up"])
    }
    tm(["send-keys", "-X", "-t", p, "select-line"])
  }
  // A slower directory refresh must never replace a newer lifecycle event.
  private var paneRevision = 0
  func nextPaneRevision() -> Int {
    paneRevision &+= 1
    return paneRevision
  }
  func publishPanes(_ snapshot: [Pane], revision: Int) {
    guard revision == paneRevision else { return }
    if panes != snapshot { panes = snapshot }
    watchConversations(snapshot)
  }
  #if CHECK
    private(set) var directoryReads = 0
  #endif
  private var refreshID = 0
  // A later pane refresh can supersede a membership change. Carry the
  // directory request forward until its snapshot actually reaches the UI.
  private var needsMembers = false
  func refresh(members: Bool = false) {
    if members || drawer || showingBoard { needsMembers = true }
    let id = active
    refreshID &+= 1
    let request = refreshID
    let revision = titleRevision
    let snapshotID = nextPaneRevision()
    Task {
      guard request == refreshID else { return }
      let readMembers = needsMembers
      #if CHECK
        if readMembers { directoryReads += 1 }
      #endif
      let (list, front) = await Task.detached { () -> ([Agent]?, [Pane]) in
        let panes = Pane.list()
        guard readMembers else { return (nil, panes) }
        let data = runData(helper, ["board", "list"]) ?? Data()
        return ((try? JSONDecoder().decode([Agent].self, from: data)) ?? [], panes)
      }.value
      if active == id && request == refreshID {
        if let list {
          needsMembers = false
          if list != agents { agents = list }
        }
        publishPanes(front, revision: snapshotID)
        var titles = Pane.titles(in: front)
        if revision != titleRevision { titles[id] = cliTitles[id] }
        if cliTitles != titles { cliTitles = titles }
      }
    }
  }
  @discardableResult func manage(_ args: [String]) -> Bool {
    defer { refresh(members: true); activity.changed() }
    guard run(helper, ["board"] + args) != nil else {
      error = L("Invalid")
      return false
    }
    return true
  }
  func validateTarget(_ pane: Pane) -> Pane? {
    guard active == pane.tab, let target = pane.target,
      let client, !client.isEmpty,
      let current = Pane.list(connectedTo: client).first(where: { $0.target == target }) else {
      error = active == pane.tab ? L("Target changed") : L("Unavailable")
      refresh()
      return nil
    }
    return current
  }
  func register(_ form: AgentForm, in pane: Pane) -> Bool {
    guard let fields = form.fields, let current = validateTarget(pane) else { return false }
    return manage(["register", current.identity] + fields)
  }
}
