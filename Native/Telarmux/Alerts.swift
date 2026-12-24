import AppKit
import UserNotifications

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
  private var deferredClick: String?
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
    if let id = deferredClick {
      deferredClick = nil
      open(id)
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
    guard !scheduled, w.layout.alertsEnabled != false else { return }
    scheduled = true
    Task {
      try? await Task.sleep(for: .milliseconds(100))
      scheduled = false
      receive(Pane.list())
    }
  }

  func receive(_ panes: [Pane]) {
    guard w.layout.alertsEnabled != false else { return }
    let now = Date.now
    let live = Set(panes.map(\.identity))
    seen = seen.filter { live.contains($0.key) }
    last = last.filter { now.timeIntervalSince($0.value) < 3 }
    for pane in panes where !pane.event.isEmpty && pane.event != seen[pane.identity] {
      let parts = pane.event.split(separator: ":")
      guard parts.count == 2, let micros = UInt64(parts[1]),
        Double(micros) / 1e6 >= since, Double(micros) / 1e6 <= now.timeIntervalSince1970 + 1,
        let tab = w.layout.tabs.first(where: { $0.id == pane.tab }) else { continue }
      let title: String
      switch parts[0] {
      case "permission": title = L("Permission alert")
      case "question": title = L("Question alert")
      case "done": title = L("Done alert")
      case "notice":
        let codex = pane.command.lowercased().contains("codex") || pane.command == "telar"
        title = codex ? L("Done alert") : L("Terminal alert")
      default: continue
      }
      seen[pane.identity] = pane.event
      let key = pane.identity + title
      guard last[key] == nil else { continue }
      last[key] = now
      let content = UNMutableNotificationContent()
      content.title = title
      content.body = w.label(pane)
      let id = tab.id + "." + pane.identity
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

  @discardableResult func open(_ id: String) -> Bool {
    guard w.terminal.surface != nil else {
      deferredClick = id
      return false
    }
    guard let pane = Pane.list().first(where: { $0.tab + "." + $0.identity == id }),
      w.layout.tabs.contains(where: { $0.id == pane.tab }) else { return false }
    w.settings = false
    w.reveal(pane)
    w.terminal.window?.deminiaturize(nil)
    w.terminal.window?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    w.focus()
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
    await open(id)
  }
}
