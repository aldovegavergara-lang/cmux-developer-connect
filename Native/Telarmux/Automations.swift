import SwiftUI

// One local snapshot per open or explicit refresh. No client is launched by a read.
struct ScheduledItem: Decodable, Sendable {
  let id: String, name: String
  let paused: Bool, followUp: Bool
  let next: Int64?, last: Int64?
  let revision: Int64
}

struct AutomationSnapshot: Decodable, Sendable {
  let codex: [ScheduledItem]?, opencode: [ScheduledItem]?
  let limited: Bool, canChange: Bool
  var claude: [URL] = []
  private enum CodingKeys: CodingKey { case codex, opencode, limited, canChange }

  static func load() -> Self? {
    guard let data = runData(helper, ["automations"]),
      var result = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
    // Claude keeps the definition even after deletion. Never infer status from it.
    let config = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"]
    let base = config.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil }
      ?? home.appendingPathComponent(".claude")
    let folder = base.appendingPathComponent("scheduled-tasks")
    let fm = FileManager.default
    func isType(_ url: URL, _ type: FileAttributeType) -> Bool {
      (try? fm.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == type
    }
    if isType(folder, .typeDirectory), let entries = fm.enumerator(at: folder,
      includingPropertiesForKeys: nil, options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]) {
      for case let url as URL in entries.prefix(200) where isType(url, .typeDirectory) {
        if isType(url.appendingPathComponent("SKILL.md"), .typeRegular) { result.claude.append(url) }
      }
      result.claude.sort { $0.lastPathComponent < $1.lastPathComponent }
    }
    return result
  }
}

@MainActor final class AutomationFeed: ObservableObject {
  @Published private(set) var snapshot: AutomationSnapshot?
  @Published private(set) var busy = false
  @Published private(set) var failed = false

  func refresh(change: ScheduledItem? = nil) {
    guard !busy else { return }
    busy = true
    failed = false
    Task {
      let (fresh, success) = await Task.detached(priority: .userInitiated) {
        var ok = true
        if let change {
          ok = runData(helper, ["automations", change.paused ? "resume" : "pause",
            change.id, String(change.revision)]) != nil
        }
        return (AutomationSnapshot.load(), ok)
      }.value
      snapshot = fresh
      failed = !success
      busy = false
    }
  }
}

struct AutomationDrawer: View {
  let w: Workspace
  @StateObject private var feed = AutomationFeed()
  @State private var paused = false
  @State private var expanded: String?
  @State private var sources = false

  private func date(_ time: Int64) -> String {
    Date(timeIntervalSince1970: Double(time) / 1000)
      .formatted(date: .abbreviated, time: .shortened)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(L("Automations")).font(.headline)
        Spacer()
        if feed.busy { ProgressView().controlSize(.small) }
        Glyph("arrow.clockwise", L("Reload tasks")) { expanded = nil; feed.refresh() }.disabled(feed.busy)
        Glyph("xmark", L("Close")) { w.toggleAutomations() }
      }
      if let data = feed.snapshot {
        let all = (data.codex ?? []) + (data.opencode ?? [])
        let count = all.filter(\.paused).count
        Picker(L("Status"), selection: $paused) {
          Text(L("Active tasks") + "  " + String(all.count - count)).tag(false)
          Text(L("paused") + "  " + String(count)).tag(true)
        }.pickerStyle(.segmented).labelsHidden().onChange(of: paused) { expanded = nil }
        if feed.failed { Text(L("Change failed")).font(.callout).foregroundStyle(.orange) }
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 6) {
            if data.codex == nil { warning("Codex") }
            if data.opencode == nil { warning("OpenCode") }
            if data.limited { Text(L("Task limit")).font(.caption).foregroundStyle(.secondary) }
            if !all.contains(where: { $0.paused == paused }) {
              Text(L("Empty")).foregroundStyle(.secondary).padding(.vertical, 8)
            }
            rows(data.codex ?? [], "Codex", editable: false)
            rows(data.opencode ?? [], "OpenCode", editable: data.canChange)
            DisclosureGroup(L("Other sources"), isExpanded: $sources) {
              VStack(alignment: .leading, spacing: 10) {
                Link("ChatGPT ↗", destination: URL(string: "https://chatgpt.com/tasks")!)
                Text(L("Verify Claude")).foregroundStyle(.secondary)
                ForEach(data.claude, id: \.self) { url in
                  Button {
                    NSWorkspace.shared.activateFileViewerSelecting([url.appendingPathComponent("SKILL.md")])
                  } label: {
                    Label(Pane.cleanTitle(url.lastPathComponent) ?? "Claude", systemImage: "folder")
                      .lineLimit(1)
                  }.buttonStyle(.plain).help(L("Open in Finder"))
                }
                provider("com.anthropic.claudefordesktop", "Claude")
              }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
            }.padding(.top, 8)
          }.padding(.horizontal, 2)
        }
      } else if !feed.busy {
        Text(L("idle")).foregroundStyle(.secondary)
      }
      Spacer(minLength: 0)
    }.padding(14).frame(width: 344)
      .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 15))
      .onAppear { feed.refresh() }
  }

  private func warning(_ source: String) -> some View {
    Text(source + " · " + L("idle")).font(.callout).foregroundStyle(.orange)
  }

  @ViewBuilder private func provider(_ bundle: String, _ title: String) -> some View {
    if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
      Button(title + " ↗") { NSWorkspace.shared.open(app) }.buttonStyle(.link)
    }
  }

  private func rows(_ items: [ScheduledItem], _ source: String, editable: Bool) -> some View {
    ForEach(items.filter { $0.paused == paused }, id: \.id) { item in
      let key = source + "/" + item.id
      let title = Pane.cleanTitle(item.name) ?? source
      let open = expanded == key
      VStack(alignment: .leading, spacing: 6) {
        Button { expanded = open ? nil : key } label: {
          HStack(spacing: 9) {
            Circle().fill(paused ? Color.secondary : Color.green).frame(width: 7, height: 7)
            VStack(alignment: .leading, spacing: 3) {
              Text(verbatim: title).lineLimit(open ? nil : 1).multilineTextAlignment(.leading)
              let time = !paused ? item.next.map { " · " + L("Next run") + " " + date($0) } : nil
              Text(source + (time ?? "")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 2)
            Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption2)
              .foregroundStyle(.secondary)
          }.contentShape(Rectangle())
        }.buttonStyle(.plain).help(title)
        if open {
          VStack(alignment: .leading, spacing: 7) {
            if item.followUp { Text(L("Follow up")) }
            if let last = item.last { Text(L("Last run") + " · " + date(last)) }
            AutomationDetails(args: [source.lowercased(), item.id, String(item.revision)])
              .id(key + "/" + String(item.revision))
            if editable {
              Button(paused ? L("Resume") : L("Pause")) {
                expanded = nil
                feed.refresh(change: item)
              }.disabled(feed.busy)
            } else if source == "Codex" {
              Text(L("Manage Codex"))
              provider("com.openai.codex", "Codex")
            } else { Text(L("idle")) }
          }.font(.callout).foregroundStyle(.secondary).padding(.leading, 16)
        }
      }.padding(8).background(Color.primary.opacity(open ? 0.05 : 0),
        in: RoundedRectangle(cornerRadius: 9))
    }
  }
}

struct RunDetail: Decodable, Sendable {
  struct Entry: Decodable, Identifiable, Sendable {
    let id: Int64, time: Int64
    let status: String, summary: Bool
  }
  let count: Int?, schedule: String?, zone: String?, model: String?, outcome: String?
  let runs: [Entry]?

  static func read<T: Decodable>(_ type: T.Type, args: [String]) -> T? {
    guard let data = runData(helper, ["automations", "detail"] + args) else { return nil }
    return try? JSONDecoder().decode(type, from: data)
  }
}

// Fetch free text only when its disclosure opens. Destroy it on collapse.
// Text is plain, selectable and never treated as a link, tool request or shell input.
private struct LocalExcerpt: View {
  private struct Excerpt: Decodable, Sendable { let text: String }
  let title: String
  let args: [String]
  @State private var open = false
  @State private var text: String?
  var body: some View {
    DisclosureGroup(isExpanded: $open) {
      if open {
        Text(verbatim: text ?? "…").font(.caption).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
          .task {
            let keys = args
            let part = await Task.detached { RunDetail.read(Excerpt.self, args: keys)?.text }.value
            guard !Task.isCancelled else { return }
            let safe = part?.unicodeScalars.filter {
              !$0.properties.isBidiControl && (!CharacterSet.controlCharacters.contains($0) || $0 == "\n")
            }
            if let safe, !safe.isEmpty {
              text = String(String.UnicodeScalarView(safe.prefix(16384))) + (safe.count > 16384 ? "…" : "")
            } else { text = L("idle") }
          }.onDisappear { text = nil }
      }
    } label: { Text(verbatim: title).font(.caption) }
  }
}

private struct AutomationDetails: View {
  let args: [String]
  @State private var detail: RunDetail?
  @State private var loaded = false
  // Simplify only an unambiguous local daily time. Preserve other rules verbatim.
  static func display(_ schedule: String) -> String {
    let rule = schedule.hasPrefix("RRULE:") ? String(schedule.dropFirst(6)) : schedule
    let fields = rule.components(separatedBy: ";")
    guard fields.count == 3, fields.contains("FREQ=DAILY"),
      let h = fields.first(where: { $0.hasPrefix("BYHOUR=") }), let hour = Int(h.dropFirst(7)),
      let m = fields.first(where: { $0.hasPrefix("BYMINUTE=") }), let minute = Int(m.dropFirst(9)),
      (0...23).contains(hour), (0...59).contains(minute),
      let time = Calendar.current.date(from: DateComponents(hour: hour, minute: minute))
    else { return rule }
    return L("Daily") + " · " + time.formatted(date: .omitted, time: .shortened)
  }
  private func status(_ raw: String) -> String {
    switch raw.uppercased() {
    case "PENDING_REVIEW": return L("Pending review")
    case "ARCHIVED": return L("Archived")
    default: return Pane.cleanTitle(raw)?.replacingOccurrences(of: "_", with: " ") ?? L("idle")
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      if let detail {
        if let schedule = detail.schedule {
          let rule = Self.display(schedule)
          Text(verbatim: [rule, detail.zone].compactMap { $0 }.joined(separator: " · "))
            .font(.caption).textSelection(.enabled).help(schedule)
        }
        if let model = detail.model { Text(verbatim: model).font(.caption) }
        LocalExcerpt(title: L("Instructions"), args: args + ["instructions"])
        if let total = detail.count {
          Text(L("Recorded runs") + " · " + String(total)).font(.callout.weight(.medium))
            .foregroundStyle(.primary)
        } else { Text(L("No run count")).font(.caption) }
        if let outcome = detail.outcome { Text(verbatim: status(outcome)) }
        if let runs = detail.runs, !runs.isEmpty {
          if runs.count < (detail.count ?? 0) { Text(L("Recent runs")).font(.caption2) }
          ForEach(runs) { run in
            let time = Date(timeIntervalSince1970: Double(run.time) / 1000)
            let label = time.formatted(date: .numeric, time: .shortened) + " · " + status(run.status)
            if run.summary {
              LocalExcerpt(title: label, args: args + [String(run.id)])
            } else { Text(verbatim: label).font(.caption) }
          }
        }
      } else { Text(loaded ? L("idle") : "…") }
    }.task {
      let keys = args
      let item = await Task.detached { RunDetail.read(RunDetail.self, args: keys) }.value
      guard !Task.isCancelled else { return }
      detail = item
      loaded = true
    }
  }
}
