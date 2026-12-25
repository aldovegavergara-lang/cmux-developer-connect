import SwiftUI

struct SessionActivity: Decodable, Equatable, Sendable {
  struct Item: Decodable, Identifiable, Equatable, Sendable {
    let id, name, state: String
    let at: TimeInterval
    let count, elapsed: Int?
    let cap, parent: String?

    var status: String {
      switch state {
      case "started": L("Working")
      case "unconfirmed": L("No completion")
      case "done": cap == nil ? L("Completed") : L("done")
      case "queued", "cancelled", "expired", "revoked": L(state)
      default: L("Activity failed")
      }
    }
    var symbol: String {
      switch state {
      case "started": "gearshape.2"
      case "unconfirmed": "questionmark.circle"
      case "done": "checkmark.circle"
      case "queued": "clock"
      case "cancelled", "revoked": "minus.circle"
      default: "exclamationmark.circle"
      }
    }
    var detail: String {
      let time = Date(timeIntervalSince1970: at).formatted(date: .omitted, time: .shortened)
      var values = [status, time]
      if let cap { values.append(cap) }
      if state != "started" && state != "unconfirmed", let elapsed {
        values.append(
          Duration.seconds(max(0, elapsed)).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2)))
      }
      return values.joined(separator: " · ")
    }
  }
  let calls, children: [Item]

  struct Branch: Identifiable {
    let item: Item
    let depth: Int
    var id: String { item.id }
  }
  // Unknown parents stay at the top level. Do not infer links from names
  // or timestamps, and keep cycles and deep input bounded.
  var tree: [Branch] {
    let ids = Set(children.map(\.id))
    let groups = Dictionary(grouping: children, by: { $0.parent ?? "" })
    var seen = Set<String>()
    var rows = [Branch]()
    func visit(_ item: Item, _ depth: Int) {
      guard seen.insert(item.id).inserted else { return }
      rows.append(Branch(item: item, depth: min(4, depth)))
      for child in groups[item.id] ?? [] { visit(child, depth + 1) }
    }
    for item in children where !ids.contains(item.parent ?? "") { visit(item, 0) }
    for item in children { visit(item, 0) }
    return rows
  }
}

@MainActor final class ActivityFeed: ObservableObject {
  @Published private(set) var snapshot: SessionActivity?
  @Published private(set) var failed = false
  private(set) var owner: String?
  private var work: Task<Void, Never>?
  private var deadline: Task<Void, Never>?
  private var dirty = false
  #if CHECK
    private(set) var reads = 0
  #endif

  private func topic(_ id: String) -> CFString { ("cl.telarmux.activity." + id) as CFString }

  func follow(_ id: String?) {
    guard owner != id else { return }
    let center = CFNotificationCenterGetDarwinNotifyCenter()
    if let owner {
      CFNotificationCenterRemoveObserver(center, nil, CFNotificationName(topic(owner)), nil)
    }
    work?.cancel()
    deadline?.cancel()
    work = nil
    dirty = false
    owner = id
    snapshot = nil
    failed = false
    guard let id else { return }
    CFNotificationCenterAddObserver(
      center, nil,
      { _, _, _, _, _ in
        DispatchQueue.main.async { Workspace.shared.activity.changed() }
      }, topic(id), nil, .deliverImmediately)
    reload()
  }

  func changed() {
    guard owner != nil else { return }
    if work != nil {
      dirty = true
      return
    }
    reload(coalesce: true)
  }

  private func reload(coalesce: Bool = false) {
    guard let id = owner else { return }
    work = Task {
      if coalesce {
        do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
      }
      guard !Task.isCancelled else { return }
      dirty = false
      #if CHECK
        reads += 1
      #endif
      let value = await Task.detached(priority: .utility) {
        guard let data = runData(helper, ["board", "activity", id]) else {
          return nil as SessionActivity?
        }
        return try? JSONDecoder().decode(SessionActivity.self, from: data)
      }.value
      guard !Task.isCancelled, owner == id else { return }
      work = nil
      if snapshot != value { snapshot = value }
      if failed != (value == nil) { failed = value == nil }
      deadline?.cancel()
      if dirty {
        changed()
        return
      }
      guard let value else { return }
      let calls = value.calls.map {
        $0.at + (["queued", "started"].contains($0.state) ? 300 : 86400)
      }
      if let next = (calls + value.children.map { $0.at + 86400 }).min() {
        deadline = Task {
          do {
            try await Task.sleep(for: .seconds(max(1, next - Date.now.timeIntervalSince1970 + 0.5)))
          } catch { return }
          changed()
        }
      }
    }
  }
}

struct ActivityView: View {
  @ObservedObject var w: Workspace
  @ObservedObject var feed: ActivityFeed
  @State private var callsOpen = true
  @State private var childrenOpen = true
  var body: some View {
    if let pane = w.pane, feed.owner == pane.identity {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(L("Activity")).font(.headline)
          Spacer()
          Text(Duration.seconds(86400).formatted(.units(allowed: [.hours], width: .narrow))).font(
            .caption
          ).foregroundStyle(.secondary)
        }
        if let rows = feed.snapshot {
          if rows.calls.isEmpty && rows.children.isEmpty {
            Text(L("No activity")).font(.callout).foregroundStyle(.secondary)
          }
          if !rows.calls.isEmpty {
            DisclosureGroup(isExpanded: $callsOpen) {
              ForEach(rows.calls) { item in
                if let target = w.panes.first(where: { $0.identity == item.id }) {
                  Button {
                    w.reveal(target)
                  } label: {
                    row(item, link: true)
                  }
                  .buttonStyle(.plain).help(w.label(target))
                } else {
                  row(item)
                }
              }
            } label: {
              title(L("Consulted"), rows.calls.count)
            }
          }
          if !rows.children.isEmpty {
            DisclosureGroup(isExpanded: $childrenOpen) {
              ForEach(rows.tree) { node in
                HStack(spacing: 4) {
                  if node.depth > 0 {
                    Image(systemName: "arrow.turn.down.right").foregroundStyle(.secondary)
                  }
                  row(node.item)
                }.padding(.leading, CGFloat(node.depth * 10))
              }
            } label: {
              title(L("Children"), rows.children.count)
            }
          }
        } else if feed.failed {
          Button(L("Retry activity")) { feed.changed() }.buttonStyle(.link)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
  }
  private func title(_ text: String, _ n: Int) -> some View {
    Text(text + " · " + String(n)).font(.callout.weight(.medium))
  }
  private func row(_ item: SessionActivity.Item, link: Bool = false) -> some View {
    HStack(spacing: 8) {
      Image(systemName: item.symbol).foregroundStyle(
        item.state == "started" ? w.layout.theme.accent :
          item.state == "done" ? Color(rgb: w.layout.theme.ansi[2]) : Color.secondary)
      VStack(alignment: .leading, spacing: 2) {
        Text(
          verbatim: item.name.isEmpty || (item.cap == nil && item.name == "default")
            ? L("Subagent") : item.name
        ).fontWeight(.medium).lineLimit(
          1)
        Text(verbatim: item.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
      }
      Spacer(minLength: 1)
      if let count = item.count { Text("×" + String(count)).font(.caption).monospacedDigit() }
      if link { Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary) }
    }.padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading).contentShape(
      Rectangle())
  }
}
