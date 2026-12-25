import GhosttyKit
import SwiftUI

func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

#if CHECK
  // AppKit reads the live pointer location separately from synthetic mouse events.
  final class MainWindow: NSWindow {
    var checkPointer: NSPoint?
    override var mouseLocationOutsideOfEventStream: NSPoint {
      checkPointer ?? super.mouseLocationOutsideOfEventStream
    }
  }
#else
  typealias MainWindow = NSWindow
#endif

@MainActor final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let w = Workspace.shared
  var window: NSWindow!
  private var strip: NSPanel?
  private var stripTopLeft: NSPoint?
  private var stripAfterFullscreen = false
  var actions = [() -> Void]()
  @objc func act(_ item: NSMenuItem) { actions[item.tag]() }
  func menus() {
    let bar = NSMenu()
    NSApp.mainMenu = bar
    func menu(_ name: String) -> NSMenu {
      let root = NSMenuItem()
      bar.addItem(root)
      let m = NSMenu(title: name)
      root.submenu = m
      return m
    }
    func item(
      _ m: NSMenu, _ name: String, _ key: String, _ mods: NSEvent.ModifierFlags = .command,
      terminalOnly: Bool = false, _ action: @escaping () -> Void
    ) {
      let i = m.addItem(withTitle: L(name), action: #selector(act), keyEquivalent: key)
      i.keyEquivalentModifierMask = mods
      i.target = self
      i.tag = actions.count
      actions.append { [weak self] in
        if name != "Hide" && name != "Quit" { self?.restoreStrip() }
        if terminalOnly && self?.w.showingBoard == true { return }
        action()
      }
    }
    let a = menu("Telarmux")
    item(a, "Settings", ",") { self.w.settings.toggle() }
    item(a, "Hide", "h") { NSApp.hide(nil) }
    item(a, "Quit", "q") { NSApp.terminate(nil) }
    let t = menu("Terminal")
    item(t, "New session", "n") { self.w.newSession() }
    item(t, "Tab", "t") { self.w.addTab() }
    item(t, "Split", "d", terminalOnly: true) { self.w.command(["split-window", "-h", "-c", "#{pane_current_path}"]) }
    item(t, "Below", "d", [.command, .shift], terminalOnly: true) {
      self.w.command(["split-window", "-v", "-c", "#{pane_current_path}"])
    }
    item(t, "Next pane", "]", terminalOnly: true) {
      tm(["select-pane", "-t", self.w.active + ":.+1"])
      self.w.focus()
      self.w.refresh()
    }
    for (key, flag, arrow) in [
      ("←", "-L", NSLeftArrowFunctionKey), ("→", "-R", NSRightArrowFunctionKey),
      ("↑", "-U", NSUpArrowFunctionKey), ("↓", "-D", NSDownArrowFunctionKey),
    ] {
      item(t, L("Resize") + " " + key, String(UnicodeScalar(arrow)!), [.command, .option], terminalOnly: true) {
        self.w.resize(flag)
      }
    }
    item(t, "Swap", "s", [.command, .shift], terminalOnly: true) { self.w.command(["swap-pane", "-D"]) }
    item(t, "Close", "w") {
      if self.w.showingBoard { self.w.focus(); return }
      let id = self.w.active
      let panes = Pane.list().filter { $0.tab == id }
      guard let target = panes.first(where: { $0.active }) else {
        self.w.error = L("Unavailable")
        return
      }
      let name = self.w.currentSpace?.tabs.first(where: { $0.id == id })?.name ?? "Terminal"
      confirm(name + " · " + target.id) {
        guard id == self.w.active else {
          self.w.error = L("Changed")
          return
        }
        if panes.count > 1 {
          self.w.closePane(target)
        } else if Pane.list().filter({ $0.tab == id }).map(\.identity) == [target.identity] {
          self.w.removeTab(id)
        } else {
          self.w.error = L("Changed")
        }
      }
    }
    let edit = menu(L("Edit"))
    for (label, sel, key) in [
      ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Cut", "cut:", "x"),
      ("All", "selectAll:", "a"), ("Undo", "undo:", "z"),
    ] {
      edit.addItem(withTitle: L(label), action: NSSelectorFromString(sel), keyEquivalent: key)
    }
    item(edit, "Search", "k") { self.w.finding = true }
    item(edit, "Next attention", "j") { self.w.nextAttention() }
    item(edit, "Sidebar", "b") { self.w.toggleSidebar() }
    item(edit, "Agents", "m", [.command, .shift]) { self.w.toggleDirectory() }
    for i in 1...9 {
      item(t, "Terminal \(i)", String(i)) {
        if let tabs = self.w.currentSpace?.tabs, tabs.count >= i { self.w.select(tabs[i - 1].id) }
      }
    }
    let windows = menu(L("Window"))
    NSApp.windowsMenu = windows
    item(windows, "Automations", "") { self.w.toggleAutomations() }
    let stripItem = windows.addItem(withTitle: L("Sessions only"), action: #selector(toggleStrip),
      keyEquivalent: "")
    stripItem.target = self
    stripItem.identifier = NSUserInterfaceItemIdentifier("session-strip")
    windows.addItem(
      withTitle: L("Minimize"), action: #selector(NSWindow.performMiniaturize(_:)),
      keyEquivalent: "m")
    windows.addItem(
      withTitle: L("Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
  }
  @objc func toggleStrip() {
    if strip != nil { restoreStrip(); return }
    guard let screen = window.screen ?? NSScreen.main, !window.isMiniaturized else { return }
    if window.styleMask.contains(.fullScreen) {
      stripAfterFullscreen = true
      window.toggleFullScreen(nil)
      return
    }
    w.settings = false
    let area = screen.visibleFrame.insetBy(dx: 8, dy: 8)
    let height = min(area.height, CGFloat(60 + 43 * w.layout.groups.reduce(0) { $0 + $1.spaces.count }))
    let size = NSSize(width: 54, height: height)
    let origin = stripTopLeft ?? NSPoint(x: area.minX, y: window.frame.maxY)
    let frame = NSRect(x: max(area.minX, min(origin.x, area.maxX - size.width)),
      y: max(area.minY, min(origin.y - height, area.maxY - height)), width: size.width, height: height)
    let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.identifier = NSUserInterfaceItemIdentifier("session-strip")
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.isMovableByWindowBackground = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.isExcludedFromWindowsMenu = true
    let host = NSHostingView(rootView: SessionStrip(w: w, board: w.board) { [weak self] in
      self?.restoreStrip()
    })
    host.sizingOptions = []
    panel.contentView = host
    strip = panel
    panel.orderFrontRegardless()
    window.orderOut(nil)
    w.terminal.rest()
    w.refresh()
  }
  func restoreStrip() {
    guard let panel = strip else { return }
    stripTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
    strip = nil
    window.makeKeyAndOrderFront(nil)
    panel.orderOut(nil)
    panel.contentView = nil
    NSApp.activate(ignoringOtherApps: true)
    w.terminal.wake()
  }
  func windowDidExitFullScreen(_ notification: Notification) {
    if stripAfterFullscreen { stripAfterFullscreen = false; toggleStrip() }
  }
  func windowDidFailToExitFullScreen(_ window: NSWindow) { stripAfterFullscreen = false }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    guard strip != nil else { return true }
    restoreStrip()
    return false
  }
  func applicationWillFinishLaunching(_ note: Notification) {
    Alerts.shared.start()
  }
  func applicationDidFinishLaunching(_ note: Notification) {
    do { try w.load() } catch {
      NSAlert(error: error).runModal()
      NSApp.terminate(nil)
      return
    }
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), nil,
      { _, _, _, _, _ in
        DispatchQueue.main.async { Workspace.shared.refresh(members: true); Workspace.shared.activity.changed() }
      }, "cl.telarmux.members" as CFString, nil, .deliverImmediately)
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), nil,
      { _, _, _, _, _ in
        DispatchQueue.main.async {
          let w = Workspace.shared
          if w.showingBoard { w.board.refresh() } else { w.board.refreshReviews() }
        }
      }, "cl.telarmux.kanban" as CFString, nil, .deliverImmediately)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), nil,
      { _, _, _, _, _ in DispatchQueue.main.async { Workspace.shared.loadConversations() } },
      "cl.telarmux.recovery" as CFString, nil, .deliverImmediately)
    w.loadConversations()
    w.board.refreshReviews()
    menus()
    let win = MainWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1140, height: 720),
      styleMask: [.titled, .resizable, .closable, .miniaturizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window = win
    win.title = "Telarmux"
    win.titlebarAppearsTransparent = true
    win.titleVisibility = .hidden
    // Let AppKit place the standard buttons on the compact row's centerline.
    win.toolbarStyle = .unifiedCompact
    win.toolbar = NSToolbar()
    win.titlebarSeparatorStyle = .none
    win.isMovableByWindowBackground = true
    win.minSize = NSSize(width: 840, height: 465)
    win.delegate = self
    let host = NSHostingView(rootView: MainView(w: w))
    host.sizingOptions = []
    win.contentView = host
    win.setContentSize(NSSize(width: 1140, height: 720))
    win.center()
    win.setFrameAutosaveName("Telarmux")
    win.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      if let self, (w.finding || w.naming != nil), event.keyCode == 53,
        (self.window.firstResponder as? NSTextView)?.hasMarkedText() != true
      {
        if w.finding { w.dismissSearch() } else { w.focus() }
        return nil
      }
      return event
    }
    DispatchQueue.main.async {
      self.w.attach()
      Alerts.shared.ready()
      #if CHECK
        check(self.w)
      #endif
    }
  }
  @objc private func didWake(_ note: Notification) { w.didWake() }
  func applicationDidBecomeActive(_ notification: Notification) {
    Alerts.shared.checkPermission()
    if let a = w.terminal.app { ghostty_app_set_focus(a, true) }
  }
  func applicationDidResignActive(_ notification: Notification) {
    if let a = w.terminal.app { ghostty_app_set_focus(a, false) }
  }
  func windowDidBecomeKey(_ notification: Notification) { restoreStrip(); w.terminal.syncKeyFocus() }
  func windowDidResignKey(_ notification: Notification) { w.terminal.syncKeyFocus() }
  func windowDidChangeOcclusionState(_ notification: Notification) {
    if window.occlusionState.contains(.visible) { w.terminal.wake() } else { w.terminal.rest() }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { strip == nil }
  func applicationWillTerminate(_ note: Notification) {
    w.stopWatching()
    w.terminal.closed = nil
    w.terminal.stop()
  }
}
umask(0o077)
for key in ProcessInfo.processInfo.environment.keys
where key.hasPrefix("CMUX_") || key.hasPrefix("TMUX") || key.hasPrefix("GHOSTTY_")
  || key.hasPrefix("CODEX_")
{ unsetenv(key) }
setenv(
  "PATH",
  bin.path + ":/opt/homebrew/bin:/usr/local/bin:" + home.path + "/.local/bin:" + home.path
    + "/.opencode/bin:/usr/bin:/bin:/usr/sbin:/sbin", 1)
setenv(
  "TERMINFO_DIRS", resources.appendingPathComponent("terminfo").path + ":/usr/share/terminfo", 1)
setenv("GHOSTTY_RESOURCES_DIR", resources.path, 1)
setenv("TELARMUX_PROFILE", socketName, 1)
setenv("TELARMUX_BIN", helper, 1)
setenv("LC_CTYPE", "UTF-8", 1)
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
