import AppKit
import UserNotifications

// Ordered by attention needed. An idle or cleared pane contributes no icon.
struct PaneActivity {
  enum Kind: Int, CaseIterable {
    case done, working, attention, question, permission

    var label: String {
      switch self {
      case .working: L("Working")
      case .done: L("Done alert")
      case .permission: L("Permission alert")
      case .question: L("Question alert")
      case .attention: L("Terminal alert")
      }
    }
  }
  let kind: Kind
  let time: TimeInterval
  let pane: Pane
  var target: String { pane.tab + "." + pane.identity }

  init?(_ pane: Pane) {
    let parts = pane.event.split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == 2, let micros = UInt64(parts[1]), micros > 0 else { return nil }
    time = Double(micros) / 1e6
    guard time <= Date.now.timeIntervalSince1970 + 1 else { return nil }
    self.pane = pane
    switch parts[0] {
    case "working": kind = .working
    case "permission": kind = .permission
    case "question": kind = .question
    case "done": kind = .done
    case "attention": kind = .attention
    case "notice":
      let codex = pane.command.lowercased().contains("codex") || pane.command == "telar"
      kind = codex ? .done : .attention
    default: return nil
    }
  }

  static func preferred(_ a: Self, _ b: Self) -> Self {
    (a.kind.rawValue, a.time) >= (b.kind.rawValue, b.time) ? a : b
  }
}

struct SidebarActivity {
  private let byTab: [String: PaneActivity]
  init(_ panes: [Pane], reviewed: [String: String]?) {
    var statuses = [String: PaneActivity]()
    for pane in panes {
      guard let item = PaneActivity(pane), reviewed?[item.target] != pane.event else { continue }
      if let previous = statuses[pane.tab] {
        statuses[pane.tab] = PaneActivity.preferred(previous, item)
      } else {
        statuses[pane.tab] = item
      }
    }
    byTab = statuses
  }
  func status(_ tabs: [Tab]) -> PaneActivity? {
    tabs.compactMap { byTab[$0.id] }.reduce(nil) { best, next in
      best.map { PaneActivity.preferred($0, next) } ?? next
    }
  }
}

/// The Darwin notification is only a wakeup. Resolve events against our
/// private tmux server, never using a title, command or path from a sender.
@MainActor final class Alerts: NSObject, UNUserNotificationCenterDelegate {
  static let shared = Alerts()
  private var w: Workspace { Workspace.shared }
  private let center = UNUserNotificationCenter.current()
  private var since = Date.now.timeIntervalSince1970
  private var seen = [String: String]()
  private var last = [String: Date]()
  private var scheduled = false
  private var checking = false
  private var deferredClick: (String, String)?
  #if CHECK
    var samples = [UNNotificationRequest]()
  #endif

  func start() {
    center.delegate = self
    CFNotificationCenterAddObserver(
      CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
        DispatchQueue.main.async { Alerts.shared.schedule() }
      }, "cl.telarmux.events" as CFString, nil, .deliverImmediately)
  }

  func ready() {
    if let (id, event) = deferredClick {
      deferredClick = nil
      open(id, expectedEvent: event)
    }
    checkPermission()
  }

  func enable(_ on: Bool) {
    since = Date.now.timeIntervalSince1970
    w.layout.alertsEnabled = on
    w.store()
    if on { checkPermission() }
    else {
      center.removeAllPendingNotificationRequests()
      center.removeAllDeliveredNotifications()
    }
  }

  func checkPermission() {
    guard !checking, socketName == "telarmux-local", w.layout.alertsEnabled != false else { return }
    checking = true
    Task {
      defer { checking = false }
      let settings = await center.notificationSettings()
      if settings.authorizationStatus == .notDetermined {
        let ok = try? await center.requestAuthorization(options: [.alert])
        w.alertsDenied = ok != true
      } else {
        w.alertsDenied = settings.authorizationStatus == .denied
      }
    }
  }

  private func schedule() {
    guard !scheduled else { return }
    scheduled = true
    Task {
      try? await Task.sleep(for: .milliseconds(100))
      scheduled = false
      let revision = w.nextPaneRevision()
      let snapshot = await Task.detached { Pane.list() }.value
      w.publishPanes(snapshot, revision: revision)
      receive(snapshot)
    }
  }

  func receive(_ panes: [Pane]) {
    guard w.layout.alertsEnabled != false else { return }
    let now = Date.now
    let live = Set(panes.map(\.identity))
    seen = seen.filter { live.contains($0.key) }
    last = last.filter { now.timeIntervalSince($0.value) < 3 }
    for pane in panes where !pane.event.isEmpty && pane.event != seen[pane.identity] {
      guard let status = PaneActivity(pane), status.time >= since, status.kind != .working,
        w.layout.tabs.contains(where: { $0.id == pane.tab }) else { continue }
      let title = status.kind.label
      seen[pane.identity] = pane.event
      let key = pane.identity + title
      guard last[key] == nil else { continue }
      last[key] = now
      let content = UNMutableNotificationContent()
      content.userInfo = ["event": pane.event]
      content.title = title
      content.body = w.label(pane)
      let id = status.target
      let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
      #if CHECK
        samples.append(request)
      #else
        if socketName == "telarmux-local" {
          center.add(request) { _ in }
        }
      #endif
    }
  }

  @discardableResult func open(_ id: String, expectedEvent: String? = nil) -> Bool {
    guard w.terminal.surface != nil else {
      if let expectedEvent { deferredClick = (id, expectedEvent) }
      return false
    }
    guard let pane = Pane.list().first(where: { $0.tab + "." + $0.identity == id }),
      expectedEvent == nil || pane.event == expectedEvent,
      w.layout.tabs.contains(where: { $0.id == pane.tab }) else { return false }
    (NSApp.delegate as? Delegate)?.restoreStrip()
    w.settings = false
    w.drawer = false
    w.reveal(pane)
    w.terminal.window?.deminiaturize(nil)
    w.terminal.window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    w.focus()
    if w.active == pane.tab, let status = PaneActivity(pane), status.kind == .done {
      w.markRead(status)
    }
    return w.active == pane.tab
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
    willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
    [.banner, .list]
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse) async {
    guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
    let id = response.notification.request.identifier
    guard let event = response.notification.request.content.userInfo["event"] as? String else { return }
    await open(id, expectedEvent: event)
  }
}
