import SwiftUI

struct AgentForm {
  var name: String
  var topics: String
  var instructions: String

  init(existing: Agent? = nil) {
    name = existing?.name ?? ""
    topics = existing?.cap ?? ""
    instructions = existing?.limits ?? L("Default instructions")
  }

  // The directory matches literal ASCII topic IDs. Show the actual IDs before
  // saving when people enter accented words or phrases.
  var tags: String? {
    let words = topics.components(separatedBy: CharacterSet(charactersIn: ",，、،"))
    guard words.count <= 8 else { return nil }
    var tags = [String]()
    for word in words {
      let latin = word.applyingTransform(.toLatin, reverse: false) ?? word
      let tag = latin.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        .split(whereSeparator: \.isWhitespace).joined(separator: "-")
      guard (1...48).contains(tag.utf8.count),
        tag.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95 })
      else { return nil }
      if !tags.contains(tag) { tags.append(tag) }
    }
    let result = tags.joined(separator: ",")
    return result.utf8.count <= 100 ? result : nil
  }

  var fields: [String]? {
    let alias = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let note = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let tags, (1...64).contains(alias.utf8.count), (1...160).contains(note.utf8.count)
    else { return nil }
    return [alias, tags, note]
  }
}

private struct CollaborationButton: ButtonStyle {
  let theme: Theme
  var primary = false
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 12, weight: .medium))
      .foregroundStyle(primary ? Color(rgb: theme.chrome) : Color(rgb: theme.foreground))
      .padding(.horizontal, 11).padding(.vertical, 7)
      .background(primary ? theme.accent : Color.primary.opacity(0.08),
        in: RoundedRectangle(cornerRadius: 7))
      .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.5)
      .contentShape(Rectangle())
  }
}

struct Directory: View {
  @ObservedObject var w: Workspace
  @State private var editing: Pane?
  @State private var project: String?
  @State private var form = AgentForm()
  @State private var showSteps = false
  @State private var showDirectory = false
  @FocusState private var naming: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: "point.3.connected.trianglepath.dotted").foregroundStyle(w.layout.theme.accent)
        Text(L("Agents")).font(.headline)
        Spacer()
        Glyph("xmark", L("Close")) { w.drawer = false; w.focus() }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 15) {
          if let pane = w.pane {
            current(pane)
          }
          if editing == nil && !w.agents.isEmpty {
            DisclosureGroup(isExpanded: $showDirectory) {
              ForEach(w.agents) { agent in
                entry(agent).padding(.vertical, 6)
              }
            } label: {
              Text(L("Registered") + " · " + String(w.agents.count)).font(.headline)
            }
          }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 3).padding(.horizontal, 3)
      }
    }.padding(14).frame(width: 300)
      .background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 15))
      .onAppear { w.refresh() }
      .onChange(of: w.pane?.identity, initial: true) { _, id in w.activity.follow(id) }
      .onDisappear { w.activity.follow(nil) }
      .task(id: showDirectory && editing == nil) {
        // Ready leases can change without a job. Only inspect them while visible.
        guard showDirectory && editing == nil else { return }
        while !Task.isCancelled {
          w.refresh()
          do { try await Task.sleep(for: .seconds(3)) } catch { return }
        }
      }
      .onChange(of: w.pane?.target) { _, target in
        if editing?.target != target { editing = nil; project = nil }
        showSteps = false
      }
  }

  private func hint(_ message: String) -> some View {
    Text(verbatim: message).font(.callout).foregroundStyle(Color(rgb: w.layout.theme.muted))
      .fixedSize(horizontal: false, vertical: true)
  }

  static func locationLine(_ location: String, client: String?) -> String? {
    client == nil || client == location ? nil : location
  }

  @ViewBuilder private func current(_ pane: Pane) -> some View {
    let existing = w.agents.first { $0.id == pane.identity }
    let client = pane.clientName
    let location = w.label(pane)
    VStack(alignment: .leading, spacing: 5) {
      Text(L("Current terminal")).font(.caption).foregroundStyle(.secondary)
      Label(client ?? location, systemImage: "terminal")
        .font(.system(size: 14, weight: .semibold)).lineLimit(2).help(client ?? location)
      if let line = Self.locationLine(location, client: client) {
        Text(verbatim: line).lineLimit(2).help(line)
      }
      if client != nil {
        if let title = pane.title, title != location, title != client {
          Text(verbatim: title).font(.callout).foregroundStyle(.secondary).lineLimit(2).help(title)
        }
      }
      if let existing, existing.name != client, existing.name != location {
        Label(existing.name, systemImage: "person.crop.circle")
          .font(.callout).foregroundStyle(.secondary).lineLimit(2).help(existing.name)
      }
    }
    if let editing, editing.target == pane.target {
      editor(editing)
    } else {
      ActivityView(w: w, feed: w.activity).id(pane.identity)
      Button {
        guard let current = w.validateTarget(pane) else { return }
        let draft = AgentSuggestion(pane: current, label: w.label(current),
          session: w.currentSpace?.name ?? "", existing: existing)
        form = draft.form
        project = draft.project
        editing = current
        naming = true
      } label: {
        Label(existing != nil ? L("Update") : client == nil ? L("Prepare") : L("Register"),
          systemImage: existing == nil ? "plus" : "pencil").frame(maxWidth: .infinity)
      }.buttonStyle(CollaborationButton(theme: w.layout.theme, primary: existing == nil))
        .disabled(pane.target == nil)
      if existing != nil {
        DisclosureGroup(L("Connect"), isExpanded: $showSteps) {
          VStack(alignment: .leading, spacing: 8) {
            hint(L("Codex setup"))
            command("telar codex")
            hint(L("Receiver setup"))
            command("telar answer codex")
            command("telar answer claude")
            command("telar answer opencode " + L("Model placeholder"))
            hint(L("Other setup"))
            command("telar mcp")
          }.padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
  }

  private func command(_ name: String) -> some View {
    Text(verbatim: name).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
      .padding(.horizontal, 8).padding(.vertical, 5)
      .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5))
  }

  @ViewBuilder private func editor(_ pane: Pane) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(L("Name")).fontWeight(.medium)
      TextField(L("Name example"), text: $form.name, axis: .vertical).lineLimit(1...3)
        .accessibilityLabel(L("Name")).focused($naming)
    }
    VStack(alignment: .leading, spacing: 5) {
      Text(L("Capabilities")).fontWeight(.medium)
      TextField(L("Topic example"), text: Binding(
        get: { form.topics }, set: { project = nil; form.topics = $0 }))
        .accessibilityLabel(L("Capabilities"))
        .task(id: project) {
          guard let label = project else { return }
          let topic = await AgentSuggestion.infer(label)
          guard !Task.isCancelled, project == label, editing?.target == pane.target,
            w.pane?.target == pane.target else { return }
          if let topic { form.topics = topic }
          project = nil
        }
      if project != nil { hint(L("Suggesting")) }
      if let tags = form.tags {
        hint(L("Topics") + " · " + tags.replacingOccurrences(of: ",", with: ", "))
      } else {
        hint(form.topics.isEmpty ? L("Topic hint") : L("Invalid topics"))
      }
    }
    VStack(alignment: .leading, spacing: 5) {
      Text(L("Limits")).fontWeight(.medium)
      TextField(L("Limits"), text: $form.instructions, axis: .vertical)
        .lineLimit(2...5).accessibilityLabel(L("Limits"))
      hint(L("Guidance"))
    }
    if form.name.utf8.count > 64 || form.instructions.utf8.count > 160 {
      hint(L("Shorten"))
    }
    HStack {
      Button(L("Cancel")) { project = nil; editing = nil; w.focus() }
      Spacer()
      Button(L("Save")) {
        if w.register(form, in: pane) {
          project = nil
          editing = nil
          showSteps = true
          w.focus()
        }
      }.buttonStyle(CollaborationButton(theme: w.layout.theme, primary: true))
        .disabled(form.fields == nil)
    }.buttonStyle(CollaborationButton(theme: w.layout.theme))
  }

  private func entry(_ agent: Agent) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Circle().fill(agent.state == "ready" ? .green : agent.state == "busy" ? .orange : .gray)
          .frame(width: 7, height: 7)
        Text(verbatim: agent.name).bold().lineLimit(2).help(agent.name)
        Spacer()
        Text(L(agent.state)).font(.caption).foregroundStyle(.secondary).fixedSize()
      }
      if let p = w.panes.first(where: { $0.identity == agent.id }) {
        Button { w.reveal(p) } label: {
          Label(w.label(p), systemImage: "terminal").lineLimit(2)
        }.buttonStyle(.link)
      }
      hint(L("Topics") + " · " + agent.cap.replacingOccurrences(of: ",", with: ", "))
      hint(L("Limits") + " · " + agent.limits)
      HStack {
        Button(agent.state == "paused" ? L("Resume") : L("Pause")) {
          w.manage([agent.state == "paused" ? "resume" : "pause", agent.id])
        }
        Button(L("Remove")) { w.manage(["remove", agent.id]) }
      }.buttonStyle(CollaborationButton(theme: w.layout.theme))
    }
  }
}
