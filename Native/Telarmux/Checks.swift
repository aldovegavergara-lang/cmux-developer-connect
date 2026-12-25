#if CHECK
  import AppKit
  import GhosttyKit
  import UserNotifications
  @MainActor func check(_ w: Workspace) {
    Task { @MainActor in
      func record(_ s: String) { FileHandle.standardError.write(Data(("CHECK " + s + "\n").utf8)) }
      @MainActor func require(_ ok: Bool, _ label: String) {
        if !ok {
          record("FAIL " + label + " " + w.error)
          exit(2)
        }
        record(label)
      }
      func delay(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
      @MainActor func type(_ text: String) {
        for char in text {
          let key: UInt16 = char == "\r" ? 36 : char == " " ? 49 : char == "\u{1b}" ? 53 : 0
          for kind in [NSEvent.EventType.keyDown, .keyUp] {
            let e = NSEvent.keyEvent(
              with: kind, location: .zero, modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime,
              windowNumber: w.terminal.window!.windowNumber, context: nil, characters: String(char),
              charactersIgnoringModifiers: String(char), isARepeat: false, keyCode: key)!
            NSApp.sendEvent(e)
          }
        }
      }
      for _ in 0..<100 {
        if !(tm(["list-clients"]) ?? "").isEmpty { break }
        await delay(20)
      }
      require(!(tm(["list-clients"]) ?? "").isEmpty, "attached")
      await delay(300)
      if let mode = ProcessInfo.processInfo.environment["TELARMUX_CHECK_RESUME"] {
        let win = w.terminal.window as! MainWindow
        let tab = w.active
        let tabs = w.layout.tabs
        let count = tabs.count
        for _ in 0..<60 {
          if w.conversations.count == count && w.pane != nil { break }
          await delay(50)
        }
        require(w.conversations.count == count, "verified bookmarks loaded")
        if mode == "live" {
          require(w.resumable(tab) == nil, "live client hides Resume")
          record("ready")
          return
        }
        let initial = Pane.list().count
        for t in tabs {
          w.select(t.id)
          await delay(90)
        }
        w.select(tab)
        w.didWake()
        w.toggleSidebar()
        w.toggleSidebar()
        await delay(450)
        require(Pane.list().count <= initial + count - 1 &&
          Pane.list().allSatisfy(\.idleShell), "wake and navigation start shells only")
        guard let saved = w.resumable(tab) else { record("FAIL missing Resume"); exit(2) }
        require(w.canResume(w.currentSpace!), "sidebar indicates recovery")
        let target = w.pane!
        let draft = "echo Draft"
        tm(["send-keys", "-t", target.id, "-l", draft])
        record("ready")
        await delay(1200)
        if mode == "browse" { return }
        let size = win.contentView!.bounds.size
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          let event = NSEvent.mouseEvent(with: kind,
            location: NSPoint(x: size.width - 239, y: size.height - 20), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
          NSApp.sendEvent(event)
          await delay(55)
        }
        await delay(600)
        require((tm(["capture-pane","-p","-t",target.id]) ?? "").contains(draft),
          "resume preserves unsubmitted input")
        if mode == "deleted" {
          require(Pane.list().count == count && w.error == L("Resume unavailable"),
            "deleted session cannot launch a replacement")
          record("done")
          return
        }
        require(w.pane?.id != target.id, "new pane focused")
        require(Pane.list().count == count+1, "click launches exactly one " + saved.client.name)
        require(w.resumable(tab) == nil, "no second resume for the launched job")
        record("resumed")
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_AUTOMATIONS"] == "1" {
        let win = w.terminal.window!
        let client = tm(["list-clients", "-F", "#{client_pid}"])
        guard let menu = NSApp.windowsMenu,
          let entry = menu.items.first(where: { $0.title == L("Automations") }) else { exit(2) }
        func toggle() { menu.performActionForItem(at: menu.index(of: entry)) }
        let original = w.terminal.frame.width
        let tab = w.active
        toggle()
        await delay(500)
        require(w.automations && !w.drawer && w.terminal.frame.width < original,
          "Window menu opens Automations next to the terminal")
        let snapshot = AutomationSnapshot.load()
        require(snapshot?.codex?.count == 3 && snapshot?.opencode?.count == 2,
          "Codex and OpenCode profiles stay separate")
        require(snapshot?.claude.count == 1 && snapshot?.codex?.first?.followUp == true,
          "Claude definitions stay outside active counts and follow-ups are identified")
        let detail = RunDetail.read(RunDetail.self, args: ["codex","b","2"])
        require(detail?.count == 12 && detail?.runs?.count == 10 &&
          detail?.runs?.first?.status == "PENDING_REVIEW", "drawer reads latest ten and retained count")
        require(RunDetail.read(RunDetail.self, args: ["codex","a","1"])?.count == nil &&
          RunDetail.read(RunDetail.self, args: ["opencode","aut_x","4"])?.count == 0,
          "distinguish missing history from zero")
        record("AUTOMATIONS idle")
        await delay(3500)
        let size = win.contentView!.bounds.size
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          let event = NSEvent.mouseEvent(with: kind,
            location: NSPoint(x: size.width - 165, y: size.height - 205), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
          NSApp.sendEvent(event)
          await delay(80)
        }
        await delay(400)
        record("AUTOMATIONS details")
        await delay(700)
        win.setContentSize(NSSize(width: 840, height: 465))
        await delay(350)
        require(w.compactSidebar && w.terminal.frame.width >= 270, "narrow drawer keeps the terminal visible")
        record("AUTOMATIONS narrow")
        await delay(600)
        w.toggleDirectory()
        require(!w.automations && w.drawer, "collaboration and automations share one drawer")
        toggle()
        require(w.automations && !w.drawer, "opening automations closes collaboration")
        w.openBoard()
        require(w.showingBoard && !w.automations, "Kanban releases the drawer")
        w.focus()
        toggle()
        await delay(180)
        toggle()
        await delay(150)
        require(!w.automations && w.active == tab && win.firstResponder === w.terminal &&
          tm(["list-clients", "-F", "#{client_pid}"]) == client, "close keeps client, tab and focus")
        record("done")
        NSApp.terminate(nil)
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_EXPERIENCE"] == "1" {
        let win = w.terminal.window as! MainWindow
        let client = tm(["list-clients", "-F", "#{client_pid}"])
        let content = win.contentView!
        let top = content.bounds.height - w.terminal.convert(w.terminal.bounds, to: nil).maxY
        require(top <= 46 && top >= 36, "tabs and search share one title row above the terminal")
        @MainActor func checkTitleRow() {
          let row = content.bounds.height - w.terminal.convert(w.terminal.bounds, to: nil).maxY
          for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            guard let button = win.standardWindowButton(kind) else { exit(2) }
            let center = content.bounds.height - button.convert(button.bounds, to: nil).midY
            require(abs(center - row / 2) <= 0.5,
              "window button \(kind.rawValue) at \(center) aligns with title row at \(row / 2)")
          }
        }
        checkTitleRow()
        @MainActor func clickControl(_ x: CGFloat, y: CGFloat? = nil) async {
          for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: kind,
              location: NSPoint(x: x, y: y ?? content.bounds.height - top / 2), modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
              context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            NSApp.sendEvent(event)
            await delay(85)
          }
        }
        @MainActor func pointAtControl(_ x: CGFloat, y: CGFloat? = nil) {
          let point = NSPoint(x: x, y: y ?? content.bounds.height - top / 2)
          win.checkPointer = point
          let now = ProcessInfo.processInfo.systemUptime
          let move = NSEvent.mouseEvent(with: .mouseMoved, location: point,
            modifierFlags: [], timestamp: now, windowNumber: win.windowNumber,
            context: nil, eventNumber: 2, clickCount: 0, pressure: 0)!
          win.sendEvent(move)
          content.mouseEntered(with: NSEvent.enterExitEvent(with: .mouseEntered,
            location: point, modifierFlags: [], timestamp: now, windowNumber: win.windowNumber,
            context: nil, eventNumber: 1, trackingNumber: 0, userData: nil)!)
          content.mouseMoved(with: move)
        }
        // AppKit ignores hover tracking outside the window under the physical
        // pointer, even when the synthetic event has the correct window number.
        // Move only this test window, never the user's pointer.
        @MainActor func positionForHover() {
          let mouse = NSEvent.mouseLocation
          guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) else { return }
          let visible = screen.visibleFrame
          let size = win.frame.size
          win.setFrameOrigin(NSPoint(
            x: max(visible.minX, min(mouse.x - size.width / 2, visible.maxX - size.width)),
            y: max(visible.minY, min(mouse.y - size.height / 2, visible.maxY - size.height))))
        }
        positionForHover()
        await delay(120)
        win.acceptsMouseMovedEvents = true
        let initial = w.layout.tabs
        let projectID = w.layout.groups[0].id
        await clickControl(96, y: 30)
        require(w.naming == nil, "collapsed New session leaves the footer empty beside the plus")
        for side in [true, false] {
          w.side = side
          await delay(180)
          let frame = w.terminal.convert(w.terminal.bounds, to: nil)
          checkTitleRow()
          let sessionY: CGFloat = side ? 30 : 66
          pointAtControl(30, y: sessionY)
          await delay(420)
          require(w.terminal.convert(w.terminal.bounds, to: nil) == frame && w.side == side,
            "New session hover preserves terminal frame and sidebar")
          pointAtControl(96, y: sessionY)
          await delay(210)
          await clickControl(96, y: sessionY)
          for _ in 0..<20 where !(win.firstResponder is NSTextView) { await delay(20) }
          win.checkPointer = nil
          require(w.side && w.naming == .newSession(projectID) && win.firstResponder is NSTextView,
            "expanded New session opens the current project's editor, sidebar \(side)")
          type("\u{1b}")
          await delay(180)
          require(w.naming == nil && w.layout.tabs == initial, "cancel leaves sessions unchanged")
        }
        await clickControl(30, y: 30)
        require(w.naming == .newSession(projectID), "immediate click on New session icon")
        type("\u{1b}")
        await delay(180)
        await clickControl(204, y: content.bounds.height - top - 64)
        require(w.naming == nil && w.layout.groups[0].folded,
          "the project header folds instead of showing a second New session button")
        await clickControl(204, y: content.bounds.height - top - 64)
        require(!w.layout.groups[0].folded, "the full project header reopens the project")
        let size = content.bounds.size
        for width in [CGFloat(1140), 840] {
          win.setContentSize(NSSize(width: width, height: 465))
          positionForHover()
          await delay(300)
          checkTitleRow()
          // The search icon borders the tabs. The other four controls stay to its right.
          await clickControl(width - 171)
          require(w.finding && win.firstResponder is NSTextView, "search by title bar click at \(width)")
          type("\u{1b}")
          await delay(180)
          pointAtControl(width - 175)
          await delay(420)
          // The expanded text to the left of the icon must also be clickable.
          await clickControl(width - 217)
          win.checkPointer = nil
          require(w.finding && win.firstResponder is NSTextView, "click expanded search title at \(width)")
          type("\u{1b}")
          await delay(180)
          await clickControl(width - 27)
          require(w.drawer, "open collaboration from title bar at \(width)")
          await clickControl(width - 27)
          require(!w.drawer && w.terminal.bounds.height >= 410, "close collaboration at \(width)")
        }
        win.setContentSize(size)
        await delay(200)
        @MainActor func searchFromMenu() async {
          let item = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] }
            .first { $0.keyEquivalent == "k" && $0.keyEquivalentModifierMask == .command }
          if let item { NSApp.sendAction(item.action!, to: item.target, from: item) }
          await delay(200)
          require(w.finding && win.firstResponder is NSTextView, "search focuses its own editor")
        }
        await clickControl(46, y: content.bounds.height - top - 23)
        await delay(250)
        require(w.showingBoard, "sidebar opens Kanban")
        await clickControl(content.bounds.width - 88, y: content.bounds.height - top - 73)
        await delay(250)
        require(w.board.draft?.stage == 0 && w.board.draft?.pane == "",
          "single New task button opens an unassigned draft")
        w.board.draft = nil
        await delay(160)
        await clickControl(46, y: content.bounds.height - top - 23)
        require(!w.showingBoard && win.firstResponder === w.terminal,
          "same sidebar button returns to the terminal")
        w.openBoard()
        await delay(250)
        let before = w.active
        await searchFromMenu()
        type("sin-resultado-zz")
        await delay(190)
        type("\u{1b}")
        await delay(220)
        require(!w.finding && w.showingBoard && w.terminal.covered && w.active == before,
          "Escape dismisses only the search, preserving Kanban")
        w.focus()
        await searchFromMenu()
        type("\u{1b}")
        await delay(200)
        require(!w.finding && win.firstResponder === w.terminal, "Escape restores the terminal focus")
        w.addSpace(0, "Café del Sur")
        let target = w.active
        w.select(before)
        await searchFromMenu()
        type("cafe del")
        await delay(280)
        type("\r")
        await delay(250)
        require(w.active == target && !w.finding, "accent-insensitive search goes to the right session")
        require(client != nil && client == tm(["list-clients", "-F", "#{client_pid}"]),
          "returning from search preserves the attached tmux client")
        w.openBoard()
        await delay(180)
        w.board.add(0)
        await delay(180)
        await searchFromMenu()
        type("\u{1b}")
        await delay(180)
        require(w.showingBoard && w.board.draft != nil && !w.finding,
          "Escape in search preserves the unsaved task")
        w.board.draft = nil
        w.focus()
        type("printf 'catálogo_%s\\n' pruebas\r")
        await delay(180)
        await searchFromMenu()
        type("CATALOGO_pruebas")
        await delay(280)
        type("\r")
        await delay(220)
        require(!w.finding && tm(["display-message", "-p", "#{pane_in_mode}"]) == "1",
          "matching ignores accents and case in the transcript")
        tm(["send-keys", "-X", "cancel"])
        require(SessionIcons.initials("Terminal 1") != SessionIcons.initials("Terminal 12"),
          "compact sessions retain the two-digit session number")
        let project = w.layout.groups[0].id
        require(w.layout.groups[0].spaces.first?.visibleTab == target,
          "new session comes first within its project")
        w.addGroup("Proyecto B")
        let other = w.active
        w.beginName(.newSession(project))
        w.finishName(.newSession(project), "Otra sesión")
        let latest = w.active
        w.select(before)
        let group = w.layout.groups[0]
        require(group.spaces.compactMap(\.visibleTab) == [latest, target, before]
          && w.layout.groups[1].spaces.compactMap(\.visibleTab) == [other],
          "switching sessions leaves project order and other projects intact")
        w.moveSpace(group.spaces[1].id, 0, group.spaces[0].id)
        w.newSession()
        w.finishName(.newSession(project), "Duplicada")
        let added = w.active
        try! w.load()
        require(w.layout.groups[0].spaces.compactMap(\.visibleTab) == [added, target, latest, before]
          && w.active == added, "newest first preserves manual order across reload")
        let settingsItem = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] }
          .first { $0.keyEquivalent == "," && $0.keyEquivalentModifierMask == .command }
        for side in [true, false] {
          w.side = side
          await delay(250)
          let frame = w.terminal.convert(w.terminal.bounds, to: nil)
          await clickControl(side ? 204 : 30, y: 30)
          await delay(300)
          require(w.settings && w.naming == nil && w.side == side,
            "settings opens from the sidebar footer without creating a group, sidebar \(side)")
          w.settings = false
          await delay(350)
          require(!w.settings && w.terminal.convert(w.terminal.bounds, to: nil) == frame,
            "closing settings preserves the terminal frame")
        }
        if let item = settingsItem { NSApp.sendAction(item.action!, to: item.target, from: item) }
        await delay(300)
        require(w.settings && !w.side, "settings shortcut keeps compact sidebar")
        w.settings = false
        await delay(300)
        record("done")
        NSApp.terminate(nil)
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_STRIP"] == "1" {
        let win = w.terminal.window!
        let frame = win.frame
        let client = tm(["list-clients","-F","#{client_pid}"])
        let pane = Pane.list().first!
        let second = tm(["split-window","-dhP","-F","#{pane_id}"])!
        tm(["set-option","-p","-t",pane.id,"@telar-event","working:1000000"])
        tm(["set-option","-p","-t",second,"@telar-event","permission:2000000"])
        w.addSpace(0, "Build")
        w.side = false
        let tab = w.active
        await delay(350)
        let toggle = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] }
          .first { $0.identifier?.rawValue == "session-strip" }
        require(toggle != nil, "window menu offers a sessions-only strip")
        @MainActor func press() {
          NSApp.sendAction(toggle!.action!, to: toggle!.target, from: toggle)
        }
        press()
        await delay(350)
        let panel = NSApp.windows.first { $0.identifier?.rawValue == "session-strip" }
        require(!win.isVisible && panel?.isVisible == true && panel!.frame.width <= 64
          && panel!.level == .floating && !panel!.isKeyWindow, "narrow nonactivating floating strip")
        require(panel!.frame.height <= 150, "strip fits two sessions without an alert row")
        let ordered = w.layout.groups[0].spaces
        require(ordered.map(\.visibleTab) == [tab, pane.tab], "strip puts the new session above the pending one")
        let status = SidebarActivity(w.panes, reviewed: w.layout.reviewed).status(ordered[1].tabs)!
        require(status.kind == .permission && status.pane.id == second,
          "permission wins over working in another split")
        record("STRIP idle")
        await delay(3700)
        tm(["set-option","-p","-t",second,"@telar-event","question:3000000"])
        w.visit(status)
        await delay(250)
        require(!win.isVisible && w.active == tab, "stale icon never opens a different message")
        // The panel is not key. Exercise the actual first click while another app has focus.
        guard let panel else { exit(2) }
        @MainActor func click(_ y: CGFloat) async {
          for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(with: kind,
              location: NSPoint(x: 27, y: panel.frame.height - y), modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
              context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
            NSApp.sendEvent(event)
            await delay(70)
          }
        }
        await click(114)  // Second session, below the newly created one.
        await delay(350)
        require(win.isVisible && !panel.isVisible && win.frame == frame && !w.side
          && w.active == pane.tab && Pane.list().contains { $0.id == second && $0.active },
          "fresh alert restores exact window, tab and split")
        press()
        await delay(250)
        press()
        await delay(250)
        require(win.isVisible && win.frame == frame && w.terminal.surface != nil
          && client == tm(["list-clients","-F","#{client_pid}"]),
          "manual restore preserves original tmux client and geometry")
        record("done")
        NSApp.terminate(nil)
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_ENDURANCE"] == "1" {
        guard socketName.hasPrefix("telarmux-telarcheck-"), w.layout.tabs.count == 1 else { exit(2) }
        for i in 2...30 {
          let space = Space(name: "QA \(i)")
          guard w.ensure(space.tabs[0].id) else { exit(2) }
          w.layout.groups[0].spaces.append(space)
        }
        w.store()
        w.refresh()
        for i in 1...400 {
          await delay(20_000)
          w.select(w.layout.tabs[i % 30].id)
          if !w.error.isEmpty { exit(2) }
        }
        NSApp.terminate(nil)
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_RESTART"] == "1" {
        if w.layout.tabs.count == 1 { w.addSpace(0, "QA") }
        await delay(350)
        w.didWake()
        record("restart ready")
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_RECOVERY"] == "1" {
        w.addSpace(0, "Recuperación")
        await delay(450)
        let original = w.layout
        let reads = w.directoryReads
        for i in 1...8 {
          w.select(original.tabs[i % 2].id)
          await delay(100)
        }
        record("directory reads during switches \(w.directoryReads - reads)")
        require(w.active == original.current && w.directoryReads == reads,
          "eight tab switches without an agent directory read")
        for action in ["register", "pause", "resume", "remove"] {
          let fields = action == "register" ? ["Example", "api", "Read only"] : []
          require(run(helper, ["board", action, "example"] + fields) != nil, "external " + action)
          let expected: String? = action == "remove" ? nil : (action == "pause" ? "paused" : "idle")
          for _ in 0..<60 {
            if w.agents.first(where: { $0.id == "example" })?.state == expected { break }
            await delay(25)
          }
          require(w.agents.first(where: { $0.id == "example" })?.state == expected,
            "hidden directory reflects " + action)
        }
        w.terminal.window?.setContentSize(NSSize(width: 840, height: 465))
        let win = w.terminal.window!
        let toggle = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] }
          .first { $0.keyEquivalent == "b" && $0.keyEquivalentModifierMask == .command }
        for board in [false, true] {
          for keyboard in [true, false] {
            if board { w.openBoard() } else { w.drawer = true }
            await delay(280)
            if keyboard, let item = toggle {
              NSApp.sendAction(item.action!, to: item.target, from: item)
            } else if !keyboard {
              for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: kind, location: NSPoint(x: 95, y: win.contentView!.bounds.height - 20),
                  modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                  context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
                NSApp.sendEvent(event)
                await delay(70)
              }
            }
            await delay(230)
            require(w.side && !w.drawer && !w.showingBoard && w.terminal.bounds.width > 550
              && w.terminal.bounds.width < 650 && win.firstResponder === w.terminal,
              "restore sidebar at minimum width, Kanban \(board), keyboard \(keyboard)")
          }
        }
        w.drawer = true
        await delay(450)
        require(w.terminal.bounds.height >= 410, "one title row at minimum size with collaboration open")
        require(w.terminal.bounds.width >= 415, "room for the terminal at minimum window size")
        w.openBoard()
        await delay(350)
        require(w.terminal.bounds.width >= 760, "room for four Kanban columns at minimum size")
        w.focus()
        await delay(200)
        let pane = Pane.list().first { $0.tab == w.active }!
        let alerts = Alerts.shared
        for client in ["codex", "claude", "opencode"] {
          for kind in ["question", "permission", "done"] {
            let payload = "printf '\\033]7501;state=" + (kind == "done" ? "done" : "blocked:kind=" + kind)
              + ":app=" + client + "\\007'"
            let n = alerts.samples.count
            tm(["send-keys","-t",pane.id,payload,"Enter"])
            await delay(500)
            require(alerts.samples.count == n+1, client + " " + kind + " request")
            let request = alerts.samples.last!
            let event = request.content.userInfo["event"] as? String
            require(event != nil && event == Pane.list().first { $0.id == pane.id }?.event,
              "notification identifies the exact event")
            w.select(original.tabs[0].id)
            require(alerts.open(request.identifier, expectedEvent:event) && w.active == original.current,
              "notification returns to source")
            tm(["send-keys","-t",pane.id,"telar notify idle","Enter"])
            await delay(250)
            require(!alerts.open(request.identifier, expectedEvent:event),"ignore stale event")
          }
          await delay(900)
        }
        guard socketName.hasPrefix("telarmux-telarcheck") else { exit(2) }
        tm(["kill-server"])
        await delay(2200)
        require(w.layout.current == original.current && w.layout.tabs == original.tabs,
          "server loss keeps names and tabs")
        require(Pane.list().contains { $0.tab == original.current && $0.identity != pane.identity },
          "reopen current shell after server loss")
        record("done")
        NSApp.terminate(nil)
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_ACTIVITY"] == "1" {
        require(Directory.locationLine("Claude Code", client: "Claude Code") == nil
          && Directory.locationLine("Backend", client: nil) == nil
          && Directory.locationLine("Backend", client: "Codex") == "Backend",
          "show only distinct terminal and agent names")
        let feed = w.activity
        let source = Pane.list().first!
        let split = tm(["split-window","-dhP","-F","#{pane_id}"])!
        let destination = Pane.list().first { $0.id == split }!
        @MainActor func wait(_ ready: () -> Bool) async {
          for _ in 0..<140 { if ready() {return}; await delay(30) }
        }
        w.refresh()
        await delay(200)
        w.drawer = true
        await wait { feed.owner == source.identity && feed.snapshot != nil }
        require(feed.snapshot?.calls.isEmpty == true, "activity follows first pane")
        await delay(1700)
        record("ACTIVITY events")
        await wait { feed.snapshot?.children.count == 2 && feed.snapshot?.calls.first?.state == "done" }
        require(feed.snapshot?.calls.first?.id == destination.identity, "MCP activity reaches drawer")
        require(feed.snapshot?.calls.first?.count == 2, "two calls in one row")
        require(feed.snapshot?.tree.map(\.depth) == [0,1], "parent above child")
        await delay(400)
        let baseline = feed.reads
        record("ACTIVITY idle")
        await delay(3900)
        require(feed.reads == baseline, "activity has no three-second poll")
        w.reveal(destination)
        await wait { feed.owner == destination.identity && feed.snapshot != nil }
        require(w.pane?.identity == destination.identity && feed.snapshot?.calls.isEmpty == true &&
          feed.snapshot?.children.isEmpty == true, "jump to destination without mixing activity")
        w.reveal(source)
        await wait { feed.snapshot?.children.count == 2 }
        require(feed.owner == source.identity && feed.snapshot?.children.count == 2, "return to source")
        record("ACTIVITY stop")
        await wait { feed.snapshot?.children.allSatisfy { $0.state == "done" } == true }
        require(feed.snapshot?.children.filter { $0.state == "done" }.count == 2, "live child completion")
        w.drawer = false
        await delay(250)
        require(feed.owner == nil && feed.snapshot == nil, "close releases activity")
        let closed = feed.reads
        record("ACTIVITY closed")
        await delay(600)
        require(feed.reads == closed && feed.owner == nil, "closed drawer stays asleep")
        record("done")
        NSApp.terminate(nil)
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_PENDING"] == "1" {
        Alerts.shared.enable(false)
        let startPane = Pane.list().first!
        let a = tm(["split-window","-dhP","-F","#{pane_id}"])!
        let b = tm(["split-window","-dvP","-F","#{pane_id}"])!
        let c = tm(["split-window","-dvP","-F","#{pane_id}","-t",a])!
        @MainActor func signal(_ id:String, _ kind:String, _ when:Int) {
          tm(["set-option","-p","-t",id,"@telar-event","\(kind):\(when)000000"])
        }
        signal(startPane.id,"working",1)
        signal(a,"question",2)
        signal(b,"permission",4)
        signal(c,"permission",3)
        w.refresh()
        await delay(250)
        let jump = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] }
          .first { $0.keyEquivalent == "j" && $0.keyEquivalentModifierMask == .command }
        @MainActor func next(_ target:String, _ label:String) async {
          if let jump { NSApp.sendAction(jump.action!, to: jump.target, from: jump) }
          await delay(180)
          require(Pane.list().first(where: { $0.active })?.id == target, label)
        }
        w.openBoard()
        await next(c,"Command-J reaches oldest permission with system alerts disabled")
        require(!w.showingBoard,"Command-J leaves Kanban for the terminal")
        await next(b,"cycles through permissions without requiring a reply")
        await next(a,"cycles to the pending question")
        let stale = w.attention.first!
        w.markRead(stale)
        require(w.attention.count == 2 && Pane.list().contains(where: { $0.event == stale.pane.event }),
          "marking read does not answer the CLI")
        let visible = SidebarActivity(w.panes, reviewed: w.layout.reviewed)
        require(visible.status(w.layout.tabs)?.pane.id == b, "next live permission replaces the read badge")
        signal(c,"idle",5)
        w.visit(stale)
        require(Pane.list().first(where: { $0.active })?.id == a, "stale event cannot jump")
        signal(b,"working",6)
        signal(a,"done",7)
        await next(a,"completion opens original split")
        tm(["select-pane","-t",startPane.id])
        await next(startPane.id,"read completion is skipped")
        signal(a,"done",8)
        await next(a,"new completion is actionable again")
        let read = SidebarActivity(w.panes, reviewed: w.layout.reviewed)
        require(read.status(w.layout.tabs)?.kind == .working, "read completion leaves working status intact")
        signal(c,"question",9)
        w.refresh()
        await delay(150)
        tm(["kill-pane","-t",c])
        await next(a,"closed pane ignored")
        record("done")
        NSApp.terminate(nil)
        return
      }
      if ProcessInfo.processInfo.environment["TELARMUX_CHECK_BOARD"] == "1" {
        let b = w.board
        w.openBoard()
        await delay(200)
        @MainActor func waitForBoard() async {
          for _ in 0..<200 { if !b.saving { break }; await delay(10) }
          guard !b.saving && b.message.isEmpty else { record("FAIL board " + b.message); exit(2) }
        }
        for rank in [1.0, 1.0, 2.0, 3.0] {
          let card = BoardTask(title: "Local \(b.cards.count)", rank: rank,
            comments: ["privado \(b.cards.count)"])
          b.commit(BoardRequest(op: "save", card: card))
          await waitForBoard()
        }
        let initial = b.cards.map(\.id)
        require(initial.count == 4, "four local cards")
        b.drop(initial[2], stage: 0, before: initial[1])
        await waitForBoard()
        require(b.cards.map(\.id) == [initial[0], initial[2], initial[1], initial[3]],
          "drop between equal ranks")
        b.commit(b.undo!, reversing: true)
        await waitForBoard()
        require(b.cards.map(\.id) == initial, "undo equal ranks")
        // Alternate inserting at the same boundary until Double runs out of room.
        var expected = initial
        for _ in 0..<125 {
          let last = expected.removeLast()
          b.drop(last, stage: 0, before: expected[2])
          expected.insert(last, at: 2)
          await waitForBoard()
          guard b.cards.map(\.id) == expected else {record("FAIL precision"); exit(2)}
        }
        let saved = b.cards
        w.focus()
        await delay(150)
        w.openBoard()
        await delay(300)
        require(b.cards == saved && b.cards.map(\.id) == expected,
          "125 repeated drops keep order and content after reopening")
        for stage in [1,2,3,0] {
          b.drop(initial[0],stage:stage)
          await waitForBoard()
          require(b.cards.first { $0.id == initial[0] }?.stage == stage,
            "repeated move to stage \(stage)")
        }
        require(b.cards.allSatisfy { $0.pane.isEmpty && $0.tab.isEmpty && !$0.comments.isEmpty },
          "all tasks stay unassigned and retain notes")
        let long = BoardTask(title: "Rutas", comments: [String(repeating: "/", count: 65490)])
        b.commit(BoardRequest(op: "save", card: long))
        await waitForBoard()
        guard let savedLong = b.cards.first(where: { $0.title == long.title }) else {exit(2)}
        let payload = try! JSONEncoder().encode(BoardRequest(op: "move", card: savedLong))
        require(payload.count < 150, "moving a long card uses only its reference")
        b.drop(savedLong.id,stage:2)
        await waitForBoard()
        require(b.cards.first(where: { $0.id == savedLong.id })?.comments == long.comments,
          "large path-heavy card survives moving")
        let current = b.cards
        require(!b.drop(savedLong.id,stage:0,before:-1) && b.cards == current,
          "stale drop cannot move an unrelated task")
        require(!b.drop(savedLong.id,stage:2) && !b.saving, "stationary drop does not write")
        let target = Pane.list().first!
        require(w.manage(["register", target.identity, "API", "api", "Read only"]),
          "register isolated queue recipient")
        for rank in [5.0, 4.0] {
          let task = BoardTask(title: "FIFO \(rank)", tab: target.tab, pane: target.identity, rank: rank,
            comments: ["private"])
          b.commit(BoardRequest(op: "save", card: task))
          await waitForBoard()
          let stored = b.cards.first { $0.title == task.title }!
          let request = BoardRequest(op: "enqueue", card: stored, cap: "api", generation: 1)
          let reference = String(decoding: try! JSONEncoder().encode(request), as: UTF8.self)
          require(!reference.contains("private") && !reference.contains("FIFO"), "queue uses only reference")
          b.commit(request)
          await waitForBoard()
        }
        require(b.queue.map(\.title) == ["FIFO 5.0", "FIFO 4.0"], "FIFO independent of Kanban order")
        w.focus()
        await delay(150)
        w.openBoard()
        await delay(300)
        require(b.queue.count == 2, "queue survives closing board")
        require((b.nextCheck ?? 0) > Date.now.timeIntervalSince1970 + 86000,
          "idle queue sleeps until expiry")
        for queued in b.queue {
          b.commit(BoardRequest(op: "cancel", card: queued))
          await waitForBoard()
        }
        require(b.queue.isEmpty, "queue clears on cancellation")
        let again = b.cards.first { $0.title == "FIFO 4.0" }!
        b.commit(BoardRequest(op: "enqueue", card: again, cap: "api", generation: 1))
        await waitForBoard()
        w.focus()
        await delay(150)
        record("MCP review")
        for _ in 0..<100 { if !b.reviews.isEmpty { break }; await delay(40) }
        require(b.cards.isEmpty && b.reviews.map(\.id) == [again.id], "receipt with board closed")
        let delegate = NSApp.delegate as! Delegate
        delegate.toggleStrip()
        await delay(180)
        require(!w.terminal.window!.isVisible, "review is available with the main window hidden")
        w.nextAttention()
        for _ in 0..<100 { if b.draft != nil { break }; await delay(40) }
        require(w.terminal.window!.isVisible && w.showingBoard && b.draft?.id == again.id && b.draft?.result == "OK",
          "attention opens the reviewed card")
        let reviewed = b.draft!
        b.draft = nil
        b.move(reviewed, to: 3)
        await waitForBoard()
        require(b.reviews.isEmpty, "completed cards leave attention")
        record("done")
        NSApp.terminate(nil)
        return
      }
      require(!Terminal.confirmPaste("echo café") && Terminal.confirmPaste("echo test\n")
        && Terminal.confirmPaste("a\rb") && Terminal.confirmPaste("\u{1b}[A"), "paste policy")
      func cursor(_ text: String) -> String? {
        text.components(separatedBy: .newlines).first { $0.hasPrefix("cursor-color = ") }
      }
      let dark = w.terminalConfig
      w.layout.light = true
      w.appearance()
      let daylight = w.terminalConfig
      require(cursor(dark) != cursor(daylight) && daylight.contains("selection-background = ")
        && daylight.components(separatedBy: "palette = ").count == 17,
        "appearance updates cursor, selection and ANSI palette")
      let legacy = try! JSONDecoder().decode(Layout.self, from: Data(contentsOf: w.file))
      require(legacy.themeID == nil && legacy.theme.id == "daylight", "legacy light layout")
      w.layout.light = false
      w.appearance()
      @MainActor func contextMenu(at point: NSPoint) -> NSMenu? {
        let click = NSEvent.mouseEvent(with: .rightMouseDown,
          location: w.terminal.convert(point, to: nil), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.terminal.window!.windowNumber,
          context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        return w.terminal.menu(for: click)
      }
      let middle = NSPoint(x: w.terminal.bounds.midX, y: w.terminal.bounds.midY)
      require(contextMenu(at: middle)?.items.contains { $0.title == L("Open in Finder") } == true,
        "terminal context menu opens Finder")
      let first = w.active
      let shell = Pane.list().first { $0.tab == first && $0.active }!
      require(w.label(shell) == w.currentSpace?.name,
        "a single terminal shows its session name without a shell or pane ID")
      require(w.cliTitles[first] == nil && Pane.list().first?.title == nil,
        "a new shell keeps the default tab name, not the host name")
      require(w.validateTarget(shell) != nil && shell.clientName == nil,
        "current terminal allows manual setup without treating the shell as an agent")
      func fixture(_ command: String, _ title: String? = nil) -> Pane {
        Pane(tab: shell.tab, id: shell.id, command: command, active: true, identity: shell.identity,
          event: "", title: title, foreground: shell.foreground)
      }
      for (command, client) in [("codex", "Codex"), ("claude", "Claude Code"), ("opencode", "OpenCode")] {
        let pane = fixture(command, "API · pruebas")
        let draft = AgentSuggestion(pane: pane, label: "Pagos", session: "Pagos", existing: nil)
        require(draft.form.name == client + " · Pagos" && draft.form.tags == "api,pruebas"
          && draft.form.instructions == L("Testing instructions") && draft.form.fields != nil
          && draft.project == nil, "local registration suggestions for " + client)
      }
      let generic = AgentSuggestion(pane: fixture("codex"), label: "Terminal · Panel 2",
        session: "Terminal", existing: nil)
      require(generic.project == nil && generic.form.fields != nil, "skip AI on generic split labels")
      let subject = "Colores de la tienda"
      let contextual = AgentSuggestion(pane: fixture("claude", "private title"), label: subject,
        session: subject, existing: nil)
      require(contextual.project == subject && !contextual.form.name.contains("private"),
        "only session name reaches local topic classifier")
      let unknown = AgentSuggestion(pane: fixture("zsh", "Codex"), label: "Terminal",
        session: subject, existing: nil)
      require(unknown.form.name.isEmpty && unknown.project == nil, "title cannot impersonate a CLI")
      let giant = AgentSuggestion(pane: fixture("opencode"), label: String(repeating: "🚀", count: 40),
        session: "Terminal", existing: nil)
      require(giant.form.fields != nil, "suggested Unicode name respects byte limit")
      var probe = AgentForm()
      probe.name = "Demo"
      probe.topics = "api"
      tm(["send-keys", "-t", shell.id, "sleep 30", "Enter"])
      await delay(300)
      let originalJob = Pane.list().first { $0.id == shell.id }!
      tm(["send-keys", "-t", shell.id, "C-c"])
      await delay(180)
      tm(["send-keys", "-t", shell.id, "sleep 30", "Enter"])
      await delay(300)
      require(originalJob.command == "sleep" && Pane.list().first?.command == "sleep",
        "same CLI restarted in the same terminal")
      require(!w.register(probe, in: originalJob), "reject a replaced foreground process")
      w.error = ""
      tm(["send-keys", "-t", shell.id, "C-c"])
      await delay(220)
      let sessionTitle = "Revisión de sesiones y terminales con títulos extensos"
      tm(["send-keys", "-t", first + ":", "-l", "printf '\\033]2;\(sessionTitle)\\007'"])
      tm(["send-keys", "-t", first + ":", "Enter"])
      await delay(450)
      require(tm(["display-message", "-p", "#{pane_title}"]) == sessionTitle, "CLI emitted OSC 2")
      require(search(w.layout, "").first?.name.hasSuffix(sessionTitle) == true,
        "tab name follows the CLI session in search")
      require(w.cliTitles[first] == sessionTitle, "live CLI title reaches the tab")
      require(Pane.cleanTitle("  A\u{202e}   B  ") == "A B" && Pane.cleanTitle(" ") == nil,
        "strip invisible direction controls and blank titles")
      tm(["send-keys", "-l", "printf '\\033]0;Segunda revisión\\007'"])
      tm(["send-keys", "Enter"])
      await delay(450)
      require(w.cliTitles[first] == "Segunda revisión", "live rename via OSC 0")
      require(!String(decoding: try! Data(contentsOf: w.file), as: UTF8.self).contains("revisión"),
        "runtime names stay out of the layout")
      w.focus()
      require(w.terminal.window?.firstResponder === w.terminal, "keyboard focus")
      type("printf 'telar_%s\\n' prueba\r")
      await delay(300)
      let txt = tm(["capture-pane", "-p", "-t", first + ":"]) ?? ""
      require(txt.contains("telar_prueba"), "keyboard " + String(txt.suffix(120)))
      w.finding = true
      await delay(250)
      type("telar_prueba")
      await delay(250)
      require(tm(["capture-pane", "-p", "-t", first + ":"]) == txt, "search never types in shell")
      require(w.terminal.window?.firstResponder is NSTextView, "search field focus")
      type("\r")
      await delay(300)
      require(
        !w.finding && tm(["display-message", "-p", "#{pane_in_mode}"]) == "1", "search submission")
      tm(["send-keys", "-X", "cancel"])
      // Exercise the actual menu action. A modal name prompt must fail the check, not hang it.
      let sentinel = Timer(timeInterval: 0.25, repeats: true) { _ in
        MainActor.assumeIsolated {
          if NSApp.modalWindow != nil {
            FileHandle.standardError.write(Data("CHECK FAIL modal name prompt\n".utf8))
            exit(2)
          }
        }
      }
      RunLoop.main.add(sentinel, forMode: .modalPanel)
      @MainActor func newSession() {
        let event = NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: .command,
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.terminal.window!.windowNumber,
          context: nil, characters: "n", charactersIgnoringModifiers: "n", isARepeat: false, keyCode: 45)!
        require(NSApp.mainMenu?.performKeyEquivalent(with: event) == true, "new session shortcut")
      }
      w.side = false
      newSession()
      await delay(300)
      require(w.side && w.terminal.window?.firstResponder is NSTextView, "inline editor focus")
      let untouched = tm(["capture-pane", "-p", "-t", first + ":"])
      type("Borrador\u{1b}")
      await delay(180)
      require(w.layout.tabs.count == 1 && w.active == first && Pane.list().count == 1
        && w.terminal.window?.firstResponder === w.terminal, "cancel without creating a session")
      w.layout.groups[0].folded = true
      newSession()
      await delay(250)
      type("Proyecto Sur\r")
      await delay(300)
      require(w.currentSpace?.name == "Proyecto Sur" && !w.layout.groups[0].folded
        && w.layout.tabs.count == 2 && w.terminal.window?.firstResponder === w.terminal,
        "inline name creates and focuses the session")
      require(tm(["capture-pane", "-p", "-t", first + ":"]) == untouched, "names stay out of shell")
      let created = w.currentSpace!.id
      w.beginName(.space(created))
      await delay(200)
      type("  API  \r")
      await delay(200)
      require(w.currentSpace?.name == "API", "rename session inline")
      w.beginName(.tab(w.active))
      await delay(200)
      type("Tests\r")
      await delay(200)
      require(w.currentSpace?.tabs.first?.name == "Tests", "rename tab inline")
      w.receiveTitle(first + ":Obsoleto")
      w.receiveTitle(w.active + ":Cambio del CLI")
      require(w.cliTitles[first] == "Segunda revisión"
        && w.currentSpace?.tabs.first?.title(w.cliTitles[w.active]) == "Tests",
        "switch ignores delayed titles and preserves manual tab names")
      w.followCLI(w.active)
      require(w.currentSpace?.tabs.first?.title("Actual") == "Actual", "resume automatic titles")
      w.removeTab(w.active)
      w.beginName(.newGroup)
      await delay(200)
      type("Equipo\r")
      await delay(250)
      require(w.layout.groups.last?.name == "Equipo", "new group inline")
      w.beginName(.group(w.layout.groups.last!.id))
      await delay(200)
      type("Trabajo\r")
      await delay(200)
      require(w.layout.groups.last?.name == "Trabajo", "rename group inline")
      w.removeTab(w.active)
      w.layout.groups.removeLast()
      w.store()
      sentinel.invalidate()
      w.addGroup("Continuidad")
      let left = w.active
      w.addTab()
      let right = w.active
      w.select(first)
      try! w.load()
      let json = try! JSONSerialization.jsonObject(with: Data(contentsOf: w.file)) as! [String: Any]
      let groups = json["groups"] as! [[String: Any]]
      let spaces = groups[1]["spaces"] as! [[String: Any]]
      require(spaces[0]["selected"] as? String == right, "previously selected tab persists")
      w.select(right)
      w.removeTab(right)
      require(w.active == left, "close stays in workspace")
      w.removeTab(left)
      w.layout.groups.removeLast()
      w.store()
      require(w.active == first && Pane.list().count == 1, "workspace close")
      let counts = [1, 10, 30]
      for n in counts {
        while w.layout.tabs.count < n {
          w.addTab()
          if !w.error.isEmpty {
            record(w.error)
            exit(3)
          }
        }
        await delay(380)
        require(Pane.list().count == n, "panes \(n)")
        let p = tm(["display-message", "-p", "#{pid}"]) ?? ""
        let client = tm(["list-clients", "-F", "#{client_pid}"]) ?? ""
        record("SAMPLE \(n) \(p) \(client)")
        await delay(8300)
        var times = [Double]()
        let l = w.layout
        for _ in 0..<20 {
          let start = ProcessInfo.processInfo.systemUptime
          let hits = await Task.detached { search(l, "telar_prueba") }.value
          guard hits.count == 1, hits.first?.tab == first else {
            record("FAIL search \(hits.count)")
            exit(4)
          }
          times.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
        }
        record("search p50 p95 \(n) \(times.sorted()[9]) \(times.sorted()[18])")
        var keys = [Double]()
        for i in 0..<12 {
          let start = ProcessInfo.processInfo.systemUptime
          type("echo test\(i)\r")
          var echoed = false
          for _ in 0..<80 {
            if tm(["capture-pane", "-p", "-t", w.active + ":"])?.contains("\ntest\(i)\n") == true {
              echoed = true
              break
            }
            await delay(1)
          }
          guard echoed else { record("FAIL no terminal echo"); exit(5) }
          keys.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
        }
        record("key→echo p50 max \(n) \(keys.sorted()[5]) \(keys.max()!)")
      }
      // Verify both sides of the 16-pane batch boundary. Split the token in
      // the command itself so that only the emitted rows match the search.
      let ordered = Pane.list()
      for i in [0, 15, 16, 29] {
        tm(["send-keys", "-t", ordered[i].id, "echo 'café_'batch_\(i)' 🧵'", "Enter"])
      }
      await delay(400)
      let fixtures = w.layout
      let across = await Task.detached { search(fixtures, "CAFE_BATCH_") }.value
      require(across.count == 4 && [0, 15, 16, 29].allSatisfy { i in
        across.contains { $0.pane == ordered[i].id && $0.tab == ordered[i].tab
          && $0.text == "café_batch_\(i) 🧵" }
      }, "accented output stays attached to the correct pane across batches")
      tm(["send-keys", "-t", first + ":", "for i in {1..5200}; do echo registro-$i; done", "Enter"])
      await delay(600)
      let longLayout = w.layout
      let clock = ProcessInfo.processInfo.systemUptime
      let longHits = await Task.detached { search(longLayout, "registro-1111") }.value
      record("long search ms " + String((ProcessInfo.processInfo.systemUptime - clock) * 1000))
      require(longHits.count == 1, "long transcript")
      let dense = await Task.detached { search(longLayout, "registro-") }.value
      require(dense.count == 120 && dense.first?.text == "registro-5200"
        && dense.last?.text == "registro-5081" && dense.last!.line - dense.first!.line == 119,
        "dense history stops at 120 unique rows with correct offsets")
      let fixtureHit = Hit(tab: first, name: "", pane: "", text: "café", line: 2)
      require(Workspace.closestLine(["", "café", ""], fixtureHit) == 1
        && Workspace.closestLine(["café", "x", "café"], fixtureHit) == 0
        && Workspace.closestLine(["", "x", "café"], fixtureHit) == 2
        && Workspace.closestLine(["café"], fixtureHit) == 0
        && Workspace.closestLine(["", "x"], fixtureHit) == nil
        && Workspace.closestLine([], fixtureHit) == nil, "jump handles shifted, repeated and missing rows")
      w.jump(longHits[0])
      let scrolled =
        Int(tm(["display-message", "-t", longHits[0].pane, "-p", "#{scroll_position}"]) ?? "") ?? 0
      require(scrolled > 4000, "scroll back " + String(scrolled))
      tm(["send-keys", "-X", "-t", longHits[0].pane, "cancel"])
      w.addGroup("Proyecto")
      let second = w.active
      w.addSpace(1, "Servicio")
      w.moveSpace(w.currentSpace!.id, 0)
      w.layout.groups[0].folded = true
      w.store()
      require(search(w.layout, "servicio").count == 1, "find folded name")
      let hit = search(w.layout, "registro-1111")[0]
      w.jump(hit)
      let selected =
        tm(["display-message", "-p", "-t", hit.pane, "#{copy_cursor_y} #{pane_in_mode}"]) ?? "-"
      record("selected line \(selected)")
      require(!w.layout.groups[0].folded && w.active == first && selected == "0 1", "jump folded")
      tm(["send-keys", "-X", "-t", hit.pane, "cancel"])
      w.select(second)
      w.command(["split-window", "-h"])
      await delay(220)
      require(Pane.list().filter { $0.tab == second }.count == 2, "split")
      let alerts = Alerts.shared
      let status = await UNUserNotificationCenter.current().notificationSettings()
      record("macOS alerts status \(status.authorizationStatus.rawValue)")
      let source = Pane.list().first { $0.tab == second && !$0.active }!
      require(!w.register(probe, in: source), "inactive split cannot be registered")
      w.error = ""
      tm(["select-pane", "-t", source.id, "-T", "Panel izquierdo"])
      await delay(180)
      require(w.cliTitles[second] != "Panel izquierdo", "inactive pane leaves the tab alone")
      tm(["select-pane", "-t", source.id])
      await delay(350)
      require(w.cliTitles[second] == "Panel izquierdo", "tab follows split selection")
      tm(["select-pane", "-t", second + ":", "-R"])
      await delay(350)
      require(w.cliTitles[second] == nil, "switching back clears the previous pane title")
      let folder = home.appendingPathComponent("Telarmux • Prueba # áé", isDirectory: true)
      try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let leftPoint = NSPoint(x: w.terminal.bounds.width * 0.25, y: w.terminal.bounds.midY)
      let rightPoint = NSPoint(x: w.terminal.bounds.width * 0.75, y: w.terminal.bounds.midY)
      let leftMenu = contextMenu(at: leftPoint)!
      let inactive = leftMenu.items[0].representedObject as! FinderTarget
      let focused = contextMenu(at: rightPoint)!.items[0].representedObject as! FinderTarget
      tm(["send-keys", "-t", source.id, "-l", "cd " + quote(folder.path)])
      tm(["send-keys", "-t", source.id, "Enter"])
      await delay(250)
      let expected = folder.resolvingSymlinksInPath().path
      // tmux can return /private/var for the same macOS directory as /var.
      func resolved(_ target: FinderTarget) -> String? {
        target.directory().map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
      }
      require(resolved(inactive) == expected && resolved(focused) != expected
        && FinderTarget(tab: second).directory() == focused.directory(),
        "Finder tracks cd in the clicked split without selecting it")
      w.command(["split-window", "-v", "-c", folder.path])
      await delay(220)
      let top = contextMenu(at: NSPoint(x: rightPoint.x, y: rightPoint.y * 1.5))!
      let bottom = contextMenu(at: NSPoint(x: rightPoint.x, y: rightPoint.y * 0.5))!
      let closedTarget = bottom.items[0].representedObject as! FinderTarget
      require(resolved(top.items[0].representedObject as! FinderTarget) != expected
        && resolved(closedTarget) == expected, "Finder vertical split geometry")
      w.command(["kill-pane"])
      await delay(180)
      require(closedTarget.directory() == nil, "Finder refuses a closed split")
      w.select(first)
      require(resolved(inactive) == expected && FinderTarget(tab: second).directory() == focused.directory()
        && w.active == first, "Finder resolves background tabs and sessions")
      let count = alerts.samples.count
      @MainActor func emit(_ command: String) {
        tm(["send-keys", "-t", source.id, "-l", command])
        tm(["send-keys", "-t", source.id, "Enter"])
      }
      let background = w.layout.tabs.first { $0.id == second }!
      @MainActor func badge() -> PaneActivity? {
        SidebarActivity(w.panes, reviewed: w.layout.reviewed).status([background])
      }
      require(PaneActivity.Kind.allCases.allSatisfy {
        NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) != nil
      }, "sidebar symbols exist")
      emit("printf '\\033]7501;state=working:app=codex\\007'")
      await delay(500)
      require(badge()?.kind == .working && alerts.samples.count == count && w.active == first,
        "background activity is silent and never steals focus")
      emit("printf '\\033]9;Approval requested: SECRET\\007'")
      for _ in 0..<60 { if alerts.samples.count > count { break }; await delay(25) }
      require(alerts.samples.count == count + 1 && w.active == first,
        "background notification without stealing focus")
      require(badge()?.kind == .permission && badge()?.pane.identity == source.identity,
        "permission icon tracks the inactive split")
      let request = alerts.samples.last!
      require(request.content.title == L("Permission alert") && !request.content.body.contains("SECRET")
        && request.content.userInfo.count == 1 && request.content.userInfo["event"] as? String == badge()?.pane.event && request.content.body == w.label(source),
        "permission notification without prompt text")
      emit("telar notify permission")
      await delay(450)
      require(alerts.samples.count == count + 1, "duplicate notification suppressed")
      emit("telar notify question")
      await delay(450)
      require(alerts.samples.last?.content.title == L("Question alert"), "question hook")
      require(badge()?.kind == .question, "question replaces permission")
      alerts.enable(false)
      emit("telar notify done")
      await delay(450)
      require(alerts.samples.count == count + 2, "notifications disabled")
      require(badge()?.kind == .done, "sidebar stays live with system alerts off")
      emit("telar notify working")
      await delay(400)
      require(badge()?.kind == .working, "next task replaces completion")
      emit("telar notify idle")
      await delay(400)
      require(badge() == nil, "idle removes badge")
      emit("telar notify question")
      await delay(400)
      let other = w.panes.first { $0.tab == second && $0.active }!
      tm(["send-keys", "-t", other.id, "telar notify working", "Enter"])
      await delay(400)
      require(badge()?.kind == .question, "pending question outranks newer work in another split")
      let target = badge()!.target
      require(alerts.open(target) && w.active == second
        && Pane.list().contains { $0.identity == source.identity && $0.active },
        "sidebar click reveals the precise split")
      tm(["send-keys", "-t", other.id, "telar notify idle", "Enter"])
      w.select(first)
      alerts.enable(true)
      emit("telar notify done")
      await delay(550)
      require(alerts.samples.last?.content.title == L("Done alert"), "task completion hook")
      require(alerts.open(alerts.samples.last!.identifier, expectedEvent: alerts.samples.last!.content.userInfo["event"] as? String) && w.active == second &&
        Pane.list().contains { $0.identity == source.identity && $0.active }
        && w.terminal.window?.firstResponder === w.terminal, "click returns to exact split")
      w.command(["select-pane", "-R"])
      let identities = Set(Pane.list().map(\.identity))
      let surface = w.terminal.surface
      func luminance(_ rgb: UInt32) -> Double {
        func linear(_ n: UInt32) -> Double {
          let v = Double(n & 255) / 255
          return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb >> 16) + 0.7152 * linear(rgb >> 8) + 0.0722 * linear(rgb) + 0.05
      }
      func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let x = luminance(a), y = luminance(b)
        return max(x, y) / min(x, y)
      }
      require(Terminal.checkedConfig("clipboard-read = deny") == nil
        && Terminal.checkedConfig("clipboard-write = deny") == nil
        && Terminal.checkedConfig(w.terminalConfig + "\ntitle-report = true") == nil
        && Terminal.checkedConfig(w.terminalConfig + "\nunknown-telarmux-key = invalid") == nil,
        "reject missing clipboard restrictions and invalid settings")
      for theme in [Theme.fjord, .mocha, .daylight, .graphite] {
        w.chooseTheme(theme)
        await delay(120)
        let loaded = try! JSONDecoder().decode(Layout.self, from: Data(contentsOf: w.file))
        let text = w.terminalConfig
        require(loaded.theme.id == theme.id && loaded.light == theme.light
          && text.contains(theme.terminalColors) && theme.ansi.count == 16,
          "persisted palette " + theme.id)
        let checked = Terminal.checkedConfig(text)
        require(checked != nil, "Ghostty accepts " + theme.id)
        if let checked { ghostty_config_free(checked) }
        let border = tm(["show-options", "-gwv", "pane-active-border-style"])
        require(border == "fg=#" + theme.hex(theme.highlight) && w.terminal.surface == surface
          && w.active == second && Set(Pane.list().map(\.identity)) == identities,
          "live panes " + theme.id)
        let chromatic = theme.ansi[1...6] + theme.ansi[9...14]
        let contrast = ratio(theme.foreground, theme.background)
        require(contrast >= 4.5 && ratio(theme.foreground, theme.selection) >= 4.5
          && ratio(theme.highlight, theme.background) >= 4.5
          && ratio(theme.highlight, theme.chrome) >= 4.5 && ratio(theme.muted, theme.chrome) >= 4.5
          && chromatic.allSatisfy { ratio($0, theme.background) >= 4.5 },
          "contrast " + theme.id + " " + String(format: "%.2f", contrast))
      }
      let original = Pane.list().first { $0.tab == second && $0.active }!
      w.command(["select-pane", "-L"])
      w.closePane(original)
      require(w.error == L("Changed") && Pane.list().filter { $0.tab == second }.count == 2,
        "stale close refused")
      w.error = ""
      w.command(["select-pane", "-R"])
      let old = tm(["display-message", "-t", second + ":", "-p", "#{pane_width}"])
      w.resize("-L")
      require(
        old != tm(["display-message", "-t", second + ":", "-p", "#{pane_width}"]), "resize width")
      w.command(["swap-pane", "-D"])
      w.command(["kill-pane"])
      require(Pane.list().filter { $0.tab == second }.count == 1, "resize swap close")
      tm(["send-keys", "-t", second + ":", "telar notify question", "Enter"])
      await delay(500)
      let stale = alerts.samples.last!.identifier
      w.removeTab(second)
      let beforeClick = w.active
      require(!alerts.open(stale) && w.active == beforeClick, "closed terminal ignores stale click")
      w.addSpace(1, "Servicio activo")
      let restored = w.active
      w.layout.size = 16
      w.layout.cursor = "block"
      w.appearance()
      try! w.load()
      require(
        w.active == restored && w.layout.size == 16 && w.layout.groups[0].spaces.count == 2, "restore"
      )
      w.drawer = true
      await delay(400)
      let terminal = w.pane!
      var form = AgentForm()
      require(form.name.isEmpty && form.fields == nil && !form.instructions.isEmpty,
        "no shell-derived agent name and an editable example")
      form.name = " Revisor "
      form.topics = " Revisión de código, PRUEBAS, pruebas "
      require(form.tags == "revision-de-codigo,pruebas" && form.fields?.first == "Revisor",
        "Spanish topics become searchable, unique capability IDs")
      var invalid = form
      invalid.topics = "pruebas,,codigo"
      require(invalid.fields == nil, "empty topic rejected")
      invalid.topics = String(repeating: "x", count: 49)
      require(invalid.fields == nil, "oversized topic rejected")
      invalid = form
      invalid.instructions = String(repeating: "á", count: 81)
      require(invalid.fields == nil, "byte limit checked before registration")
      require(!w.register(form, in: shell) && w.error == L("Unavailable"),
        "stale form cannot register in a different terminal")
      w.error = ""
      require(w.register(form, in: terminal), "register in the current terminal")
      await delay(350)
      let saved = w.agents.first { $0.id == terminal.identity }
      require(saved?.state == "idle" && saved?.name == "Revisor" &&
        saved?.cap == form.tags && saved?.limits == form.instructions,
        "registration preserves instructions without claiming availability")
      let savedForm = AgentSuggestion(pane: fixture("codex", "api"), label: subject,
        session: subject, existing: saved).form
      require(savedForm.fields == form.fields, "edit preserves registered fields")
      require(w.manage(["remove", terminal.identity]), "remove registration")
      record("DRAWER")
      await delay(4000)
      let board = w.board
      let clientID = tm(["list-clients","-F","#{client_pid}"])
      let server = tm(["display-message","-p","#{pid}"])!
      w.openBoard()
      await delay(400)
      require(w.showingBoard && w.terminal.covered && w.terminal.window?.firstResponder !== w.terminal,
        "board has no terminal input or rendering")
      @MainActor func settle() async {
        for _ in 0..<100 { if !board.saving { break }; await delay(10) }
        require(!board.saving && board.message.isEmpty, "task write")
      }
      board.add(0)
      var row = board.draft!
      require(row.pane.isEmpty && row.tab.isEmpty && row.start == nil, "independent task default")
      row.title = "Prueba local"
      row.steps = [.init(text:"Paso")]
      row.comments = ["Revisión privada"]
      board.commit(BoardRequest(op:"save", card:row))
      await settle()
      guard let local = board.cards.first else { record("FAIL empty board"); exit(2) }
      require(local.matches("revision","",label:"") && !local.matches("revision","other",label:""),
        "accent insensitive search and no session filter")
      require(!board.drop(-1, stage:3), "reject foreign drop")
      require(board.drop(local.id, stage:3), "drop across columns")
      await settle()
      require(board.cards.first?.stage == 3,"local completion")
      board.commit(board.undo!,reversing:true)
      await settle()
      require(board.cards.first?.stage == 0,"undo stage")
      var linkedTask = row
      linkedTask.title = "Segundo"
      linkedTask.rank = 2
      linkedTask.pane = terminal.identity
      linkedTask.tab = terminal.tab
      board.commit(BoardRequest(op:"save",card:linkedTask))
      await settle()
      require(board.drop(board.cards.last!.id, stage:0, before:local.id),
        "drop before another card")
      await settle()
      require(board.cards.first?.title == linkedTask.title,"reorder in lane")
      board.commit(BoardRequest(op:"delete",card:board.cards.first))
      await settle()
      require(board.cards.count == 1,"delete")
      board.commit(board.undo!,reversing:true)
      await settle()
      require(board.cards.count == 2 && board.cards.first?.pane == terminal.identity, "undo delete")
      record("SAMPLE board \(server) \(clientID!)")
      await delay(4000)
      w.focus()
      await delay(350)
      require(board.cards.isEmpty && !w.terminal.covered && clientID == tm(["list-clients","-F","#{client_pid}"]),
        "board releases cards without replacing client")
      w.openBoard()
      await delay(350)
      require(board.cards.count == 2 && board.cards.last?.comments == row.comments, "reload after closing board")
      w.reveal(terminal)
      await delay(350)
      require(w.active == terminal.tab && !w.showingBoard, "return to exact terminal")
      require(w.error.isEmpty, "done")
      NSApp.terminate(nil)
    }
  }
#endif
