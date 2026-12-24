import AppKit
import SwiftUI

@MainActor func confirm(_ title: String, _ action: () -> Void) {
  let a = NSAlert()
  a.messageText = title
  a.informativeText = L("Stop")
  a.addButton(withTitle: L("Cancel"))
  a.addButton(withTitle: L("Close")).hasDestructiveAction = true
  if a.runModal() == .alertSecondButtonReturn { action() }
}
struct Host: NSViewRepresentable {
  func makeNSView(context: Context) -> Terminal { .shared }
  func updateNSView(_ view: Terminal, context: Context) {}
}
struct Glyph: View {
  let icon: String, title: String, action: () -> Void
  @State var hover = false
  init(_ icon: String, _ title: String, _ action: @escaping () -> Void) {
    self.icon = icon
    self.title = title
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      Image(systemName: icon).frame(width: 26, height: 25).background(
        hover ? Color.primary.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 6))
    }
    .buttonStyle(.plain).onHover { hover = $0 }.help(title).accessibilityLabel(title)
  }
}
struct NameEditor: View {
  @ObservedObject var w: Workspace
  let target: NameTarget
  @State private var text: String

  init(_ w: Workspace, _ target: NameTarget, _ initial: String) {
    self.w = w
    self.target = target
    _text = State(initialValue: initial)
  }
  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: target.icon).frame(width: 17).foregroundStyle(w.layout.theme.accent)
      FocusedInput(query: $text, placeholder: target.title, onBlur: { w.cancelName(target) }) {
        w.finishName(target, text)
      }.frame(height: 19).padding(.leading, 4)
      Button { w.focus() } label: {
        Image(systemName: "xmark").font(.system(size: 10, weight: .medium))
          .foregroundStyle(.secondary).frame(width: 20, height: 25).contentShape(Rectangle())
      }.help(L("Cancel")).accessibilityLabel(L("Cancel"))
      Button { w.finishName(target, text) } label: {
        Image(systemName: "checkmark.circle.fill").font(.system(size: 17))
          .foregroundStyle(w.layout.theme.accent).frame(width: 21, height: 25).contentShape(Rectangle())
      }.help(L("Save")).accessibilityLabel(L("Save"))
        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }.buttonStyle(.plain).padding(.leading, 12).padding(.trailing, 7).frame(height: 33)
      .background(w.layout.theme.accent.opacity(0.075), in: RoundedRectangle(cornerRadius: 7))
      .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(w.layout.theme.accent.opacity(0.78)))
  }
}
extension PaneActivity.Kind {
  var symbol: String {
    switch self {
    case .working: "gearshape.2.fill"
    case .done: "checkmark.circle.fill"
    case .question: "questionmark.bubble.fill"
    case .permission: "hand.raised.fill"
    case .attention: "exclamationmark.triangle.fill"
    }
  }

  func color(_ theme: Theme) -> Color {
    let index = switch self {
    case .working: 4
    case .done: 2
    case .question: 5
    case .permission: 3
    case .attention: 1
    }
    return Color(rgb: theme.ansi[index])
  }
}

struct Sidebar: View {
  @ObservedObject var w: Workspace
  var body: some View {
    let activity = SidebarActivity(w.panes)
    VStack(spacing: 0) {
      HStack {
        Image(systemName: "terminal.fill").foregroundStyle(w.layout.theme.accent)
        Text("Telarmux").font(.system(size: 14, weight: .semibold))
        Spacer()
        Glyph("folder.badge.plus", L("New group")) { w.beginName(.newGroup) }
      }.padding(.horizontal, 14).frame(height: 42)
      ScrollViewReader { reader in
        ScrollView {
          VStack(spacing: 5) {
            ForEach(Array(w.layout.groups.enumerated()), id: \.element.id) { i, g in
              if w.naming == .group(g.id) {
                NameEditor(w, .group(g.id), g.name).id(NameTarget.group(g.id))
              } else { group(g, i, g.folded ? activity.status(g.spaces.flatMap(\.tabs)) : nil) }
              if !g.folded {
                ForEach(g.spaces) { s in
                  if w.naming == .space(s.id) {
                    NameEditor(w, .space(s.id), s.name).id(NameTarget.space(s.id))
                  } else { row(s, i, activity.status(s.tabs)).id(s.id) }
                }
              }
              if w.naming == .newSession(g.id) {
                NameEditor(w, .newSession(g.id), suggestedName("Terminal", g.spaces.map(\.name))).id(NameTarget.newSession(g.id))
              }
            }
            if w.naming == .newGroup {
              NameEditor(w, .newGroup, suggestedName(L("New group"), w.layout.groups.map(\.name)))
                .id(NameTarget.newGroup)
            }
          }.padding(.horizontal, 8).padding(.bottom, 6)
        }.onChange(of: w.naming, initial: true) { _, target in
          if let target { reader.scrollTo(target) }
        }.onChange(of: w.currentSpace?.id) { _, id in
          if let id { reader.scrollTo(id) }
        }
      }
      Spacer(minLength: 0)
      Divider().opacity(0.22)
      Button { w.newSession() } label: {
        HStack {
          Image(systemName: "plus")
          Text(L("New session"))
          Spacer()
          Text("⌘N").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).frame(height: 42).contentShape(Rectangle())
      }.buttonStyle(.plain)
    }.frame(width: 218)
  }
  func suggestedName(_ base: String, _ existing: [String]) -> String {
    let names = Set(existing)
    if !names.contains(base) { return base }
    var n = 2
    while names.contains("\(base) \(n)") { n += 1 }
    return "\(base) \(n)"
  }
  func indicator(_ status: PaneActivity) -> some View {
    Button { Alerts.shared.open(status.target) } label: {
      Image(systemName: status.kind.symbol)
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(status.kind.color(w.layout.theme))
        .frame(width: 26, height: 27).contentShape(Rectangle())
    }.buttonStyle(.plain).help(status.kind.label)
      .accessibilityLabel(status.kind.label + " · " + w.label(status.pane))
  }
  func group(_ g: Group, _ i: Int, _ status: PaneActivity?) -> some View {
    HStack(spacing: 6) {
      Button {
        w.layout.groups[i].folded.toggle()
        w.store()
      } label: {
        HStack {
          Image(systemName: g.folded ? "chevron.right" : "chevron.down").font(.system(size: 10))
            .frame(width: 12)
          Text(g.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
          Text("\(g.spaces.count)").font(.caption).foregroundStyle(.tertiary)
          Spacer()
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      if let status { indicator(status) }
      Glyph("plus", L("New session")) { w.beginName(.newSession(g.id)) }
    }.foregroundStyle(.secondary).padding(.leading, 7).padding(.top, 7)
      .dropDestination(for: String.self) { values, _ in
        guard let id = values.first else { return false }
        w.moveSpace(id, i)
        return true
      }
      .contextMenu {
        Button(L("Rename")) {
          w.beginName(.group(g.id))
        }
        Button(L("Up")) {
          w.layout.groups.swapAt(i, i - 1)
          w.store()
        }.disabled(i == 0)
        Button(L("Down")) {
          w.layout.groups.swapAt(i, i + 1)
          w.store()
        }.disabled(i + 1 == w.layout.groups.count)
        if g.spaces.isEmpty {
          Button(L("Remove")) {
            w.layout.groups.remove(at: i)
            w.store()
          }
        }
      }
  }
  func row(_ s: Space, _ i: Int, _ status: PaneActivity?) -> some View {
    let selected = w.currentSpace?.id == s.id
    return HStack(spacing: 0) {
      Button {
        if !selected, let next = s.visibleTab { w.select(next) } else { w.focus() }
      } label: {
        HStack(spacing: 9) {
          Image(systemName: "terminal").foregroundStyle(selected ? w.layout.theme.accent : Color.secondary)
          Text(s.name).lineLimit(1)
          Spacer(minLength: 0)
          if s.tabs.count > 1 { Text("\(s.tabs.count)").font(.caption).foregroundStyle(.secondary) }
          if selected && status == nil { Circle().fill(w.layout.theme.accent).frame(width: 6, height: 6) }
        }.padding(.leading, 12).padding(.trailing, status == nil ? 12 : 3)
          .frame(height: 33).contentShape(Rectangle())
      }.buttonStyle(.plain)
      if let status { indicator(status).padding(.trailing, 6) }
    }.background(
      selected ? w.layout.theme.accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 7)
    )
      .draggable(s.id)
      .dropDestination(for: String.self) { values, _ in
        guard let id = values.first else { return false }
        w.moveSpace(id, i, s.id)
        return true
      }
      .contextMenu {
        if let tab = s.visibleTab {
          Button { w.openInFinder(FinderTarget(tab: tab)) } label: {
            Label(L("Open in Finder"), systemImage: "folder")
          }
        }
        Button(L("Rename")) {
          w.beginName(.space(s.id))
        }
        Menu(L("Move")) {
          ForEach(Array(w.layout.groups.enumerated()), id: \.element.id) { j, g in
            Button(g.name) { w.moveSpace(s.id, j) }
          }
        }
        Button(L("Close")) { confirm(s.name) { for t in s.tabs { w.removeTab(t.id) } } }
      }
  }
}
struct FinderView: View {
  @ObservedObject var w: Workspace
  @State var q = ""
  @State var index = 0
  @State var hits = [Hit]()
  func step(_ n: Int) { if !hits.isEmpty { index = (index + n + hits.count) % hits.count } }
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Image(systemName: "magnifyingglass")
        FocusedInput(query: $q, move: step) {
          if hits.indices.contains(index) { w.jump(hits[index]) }
        }
        .frame(height: 21)
        Glyph("xmark", L("Close")) { w.focus() }
      }.padding(12)
      Divider().opacity(0.22)
      ScrollViewReader { reader in
        ScrollView {
          VStack(spacing: 2) {
            ForEach(Array(hits.enumerated()), id: \.element.id) { i, h in
              Button {
                w.jump(h)
              } label: {
                VStack(alignment: .leading, spacing: 3) {
                  Text(h.name).foregroundStyle(h.text.isEmpty ? .primary : .secondary).lineLimit(1)
                  if !h.text.isEmpty {
                    Text(h.text).font(.system(size: 12, design: .monospaced)).lineLimit(2)
                  }
                }.padding(9).frame(maxWidth: .infinity, alignment: .leading).background(
                  index == i ? w.layout.theme.accent.opacity(0.19) : .clear, in: RoundedRectangle(cornerRadius: 6))
              }.buttonStyle(.plain).id(h.id)
            }
            if hits.isEmpty { Text(L("Empty")).foregroundStyle(.secondary).padding() }
          }.padding(5)
        }.onChange(of: index) { _, i in if hits.indices.contains(i) { reader.scrollTo(hits[i].id) }
        }
      }.frame(height: 290)
    }.frame(width: 530).background(Color(rgb: w.layout.theme.chrome), in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(.primary.opacity(0.12))).shadow(
        radius: 22, y: 12
      )
      .task(id: q) {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        let layout = w.layout
        hits = []
        index = 0
        if !text.isEmpty { try? await Task.sleep(for: .milliseconds(80)) }
        guard !Task.isCancelled else { return }
        let job = Task.detached { search(layout, text) }
        let result = await withTaskCancellationHandler(
          operation: { await job.value }, onCancel: { job.cancel() })
        if !Task.isCancelled { hits = result }
      }
  }
}
struct Directory: View {
  @ObservedObject var w: Workspace
  @State var editing = false
  @State var name = ""
  @State var cap = ""
  @State var limits = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Image(systemName: "point.3.connected.trianglepath.dotted")
        Text(L("Agents")).bold()
        Spacer()
        Glyph("xmark", L("Close")) { w.drawer = false }
      }
      Divider().opacity(0.22)
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          ForEach(w.agents) { a in
            VStack(alignment: .leading, spacing: 6) {
              HStack {
                Circle().fill(a.state == "ready" ? .green : a.state == "busy" ? .orange : .gray)
                  .frame(width: 7, height: 7)
                Text(a.name).bold()
                Spacer()
                Text(L(a.state)).font(.caption).foregroundStyle(.secondary)
              }
              if let p = w.panes.first(where: { $0.identity == a.id }) {
                Button(w.label(p)) { w.reveal(p) }.buttonStyle(.link).lineLimit(1)
              }
              Text(a.cap).foregroundStyle(w.layout.theme.accent)
              Text(a.limits).foregroundStyle(.secondary)
              Text(a.id + " · " + L(a.last)).font(.caption.monospaced()).foregroundStyle(.secondary)
                .textSelection(.enabled)
              HStack {
                Button(a.state == "paused" ? L("Resume") : L("Pause")) {
                  w.manage([a.state == "paused" ? "resume" : "pause", a.id])
                }
                Button(L("Remove")) { w.manage(["remove", a.id]) }
              }.controlSize(.small)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Divider().opacity(0.22)
          }
          if let p = w.pane {
            Text(p.command + "  ·  " + p.id).font(.system(.caption, design: .monospaced))
            if editing {
              TextField(L("Name"), text: $name)
              TextField(L("Capabilities"), text: $cap)
              TextField(L("Limits"), text: $limits)
              HStack {
                Button(L("Save")) {
                  w.manage(["register", p.identity, name, cap, limits])
                  editing = false
                }.disabled(name.isEmpty || cap.isEmpty || limits.isEmpty)
                Button(L("Cancel")) { editing = false }
              }
            } else {
              let existing = w.agents.first(where: { $0.id == p.identity })
              Button(existing == nil ? L("Register") : L("Update")) {
                name = existing?.name ?? p.command
                cap = existing?.cap ?? ""
                limits = existing?.limits ?? ""
                editing = true
              }
            }
            Text(L("Connect")).font(.callout).foregroundStyle(.secondary).fixedSize(
              horizontal: false, vertical: true)
            Text("telar mcp").font(.caption.monospaced()).textSelection(.enabled)
            if w.agents.contains(where: { $0.id == p.identity }) {
              Text("telar codex").font(.caption.monospaced()).foregroundStyle(w.layout.theme.accent).textSelection(
                .enabled)
            }
          }
        }
      }
    }.padding(15).frame(width: 267)
      .task {
        while !Task.isCancelled {
          w.refresh()
          try? await Task.sleep(for: .seconds(3))
        }
      }
      .onChange(of: w.pane?.identity) { _, _ in editing = false }
  }
}
struct ThemeTile: View {
  let theme: Theme
  let selected: Bool
  let action: () -> Void
  @State private var hovered = false

  var body: some View {
    Button(action: action) {
      VStack(spacing: 0) {
        HStack(spacing: 6) {
          Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
            .foregroundStyle(theme.accent)
          ForEach([2, 4, 5], id: \.self) { i in
            Capsule().fill(Color(rgb: theme.ansi[i])).frame(width: i == 4 ? 29 : 16, height: 4)
          }
          Spacer(minLength: 0)
        }.padding(.horizontal, 11).frame(height: 29).background(Color(rgb: theme.background))
        HStack {
          Text(theme.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
          Spacer(minLength: 0)
          if selected {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.accent)
          }
        }.padding(.horizontal, 10).frame(height: 29).foregroundStyle(Color(rgb: theme.foreground))
      }.background(Color(rgb: theme.chrome)).clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(
          selected ? theme.accent : Color.primary.opacity(hovered ? 0.45 : 0.16),
          lineWidth: selected ? 2 : 1))
    }.buttonStyle(.plain).onHover { hovered = $0 }
      .accessibilityLabel(theme.title).accessibilityAddTraits(selected ? .isSelected : [])
  }
}
struct MainView: View {
  @State private var hoveredTab: String?
  @ObservedObject var w: Workspace
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Glyph("sidebar.left", L("Sidebar")) { w.side.toggle() }.padding(.leading, 80)
        Spacer()
        Button {
          w.finding = true
        } label: {
          HStack {
            Image(systemName: "magnifyingglass")
            Text(L("Search")).lineLimit(1)
            Spacer()
            Text("⌘K").font(.caption)
          }
          .padding(.horizontal, 11).frame(maxWidth: 420).frame(height: 28).foregroundStyle(
            .secondary
          )
          .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
          .overlay(RoundedRectangle(cornerRadius: 7).stroke(.primary.opacity(0.12)))
        }.buttonStyle(.plain)
        Spacer()
        Button {
          w.drawer.toggle()
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "point.3.connected.trianglepath.dotted")
            Text("MCP")
            Text("\(w.agents.count)").foregroundStyle(w.layout.theme.accent)
          }
        }.buttonStyle(.plain).help(L("Agents"))
        Glyph("gearshape", L("Settings")) { w.settings.toggle() }.popover(isPresented: $w.settings)
        { settings }
      }.padding(.trailing, 12).frame(height: 45)
      Divider().opacity(0.22)
      HStack(spacing: 0) {
        if w.side {
          Sidebar(w: w)
          Divider().opacity(0.22)
        }
        VStack(spacing: 0) {
          tabs
          Divider().opacity(0.22)
          Host().frame(maxWidth: .infinity, maxHeight: .infinity)
        }.frame(minWidth: 320)
          .overlayPreferenceValue(TitleAnchor.self) { item in
            if let item, !w.finding && w.naming == nil {
              GeometryReader { proxy in
                let box = proxy[item.bounds]
                let width = min(430, proxy.size.width - 20)
                TitleTip(title: item.title, theme: w.layout.theme)
                  .frame(width: width, alignment: .leading)
                  .offset(x: min(max(10, box.minX), proxy.size.width - width - 10),
                    y: box.maxY + 10)
                  .id(hoveredTab)
              }.allowsHitTesting(false)
            }
          }
        if w.drawer {
          Divider().opacity(0.22)
          Directory(w: w)
        }
      }
    }.background(Color(rgb: w.layout.theme.chrome))
      .foregroundStyle(Color(rgb: w.layout.theme.foreground), Color(rgb: w.layout.theme.muted))
      .overlay(alignment: .top) {
        if w.finding {
          ZStack(alignment: .top) {
            Color.black.opacity(0.17).onTapGesture { w.focus() }
            FinderView(w: w).padding(.top, 12)
          }
        }
      }.ignoresSafeArea().tint(w.layout.theme.accent)
      .alert(
        w.error, isPresented: Binding(get: { !w.error.isEmpty }, set: { if !$0 { w.error = "" } })
      ) { Button("OK") {} }
  }
  var tabs: some View {
    HStack(spacing: 4) {
      ScrollViewReader { reader in
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 0) {
            ForEach(w.currentSpace?.tabs ?? []) { t in
              let title = t.title(w.cliTitles[t.id])
              if w.naming == .tab(t.id) {
                NameEditor(w, .tab(t.id), title).frame(width: 210).id(t.id)
              } else {
                HStack(spacing: 6) {
                  Button {
                    w.select(t.id)
                  } label: {
                    HStack {
                      Image(systemName: "terminal")
                      TabTitle(title: title, scrolling: t.id == w.active || hoveredTab == t.id,
                        color: Color(rgb: w.layout.theme.foreground))
                    }.padding(.leading, 12).frame(height: 36).contentShape(Rectangle())
                  }.buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: title))
                    .onHover { inside in
                      if inside { hoveredTab = t.id }
                      else if hoveredTab == t.id { hoveredTab = nil }
                    }
                    .anchorPreference(key: TitleAnchor.self, value: .bounds) { bounds in
                      hoveredTab == t.id ? TitleAnchor.Item(title: title, bounds: bounds) : nil
                    }
                  Glyph("xmark", L("Close")) { confirm(title) { w.removeTab(t.id) } }.font(
                    .system(size: 10))
                }.frame(height: 36).background(
                  t.id == w.active ? Color.primary.opacity(0.045) : .clear
                )
                .overlay(alignment: .bottom) { if t.id == w.active { w.layout.theme.accent.frame(height: 2) } }.id(
                  t.id
                )
                .contextMenu {
                  Button { w.openInFinder(FinderTarget(tab: t.id)) } label: {
                    Label(L("Open in Finder"), systemImage: "folder")
                  }
                  Button(L("Rename")) {
                    w.beginName(.tab(t.id))
                  }
                  if t.hasAlias {
                    Button(L("Use CLI title")) { w.followCLI(t.id) }
                  }
                }.draggable(t.id)
                .dropDestination(for: String.self) { values, _ in
                  guard let id = values.first, let (g, s, _) = w.layout.location,
                    let tabs = w.currentSpace?.tabs, let a = tabs.firstIndex(where: { $0.id == id }),
                    let b = tabs.firstIndex(of: t)
                  else { return false }
                  w.layout.groups[g].spaces[s].tabs.swapAt(a, b)
                  w.store()
                  return true
                }
              }
            }
            Glyph("plus", L("Tab")) { w.addTab() }
          }
        }.onChange(of: w.active) { _, id in reader.scrollTo(id) }
          .onChange(of: w.naming) { _, target in
            if case .tab(let id) = target { reader.scrollTo(id) }
          }
      }
      Glyph("rectangle.split.2x1", L("Split")) {
        w.command(["split-window", "-h", "-c", "#{pane_current_path}"])
      }
      Glyph("rectangle.split.1x2", L("Below")) {
        w.command(["split-window", "-v", "-c", "#{pane_current_path}"])
      }
    }.padding(.trailing, 8).frame(height: 36)
  }
  var settings: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text(L("Settings")).font(.headline)
      VStack(alignment: .leading, spacing: 9) {
        Text(L("Theme")).font(.subheadline).foregroundStyle(.secondary)
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
          ForEach(Theme.all) { theme in
            ThemeTile(theme: theme, selected: w.layout.theme.id == theme.id) {
              w.chooseTheme(theme)
            }
          }
        }
      }
      Divider().opacity(0.22)
      Toggle(L("Alerts"), isOn: Binding(
        get: { w.layout.alertsEnabled ?? true },
        set: { Alerts.shared.enable($0) }))
      if w.alertsDenied && (w.layout.alertsEnabled ?? true) {
        Button(L("Allow alerts")) {
          if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
          }
        }.buttonStyle(.link).font(.caption)
      }
      Stepper(L("Font") + "  \(w.layout.size)", value: $w.layout.size, in: 9...34).onChange(
        of: w.layout.size
      ) { w.appearance() }
      Picker(L("Cursor"), selection: $w.layout.cursor) {
        ForEach(["bar", "block", "underline"], id: \.self) { Text(L($0)) }
      }.onChange(of: w.layout.cursor) { w.appearance() }
    }.padding(18).frame(width: 302)
      .presentationBackground(Color(rgb: w.layout.theme.chrome))
      .foregroundStyle(Color(rgb: w.layout.theme.foreground), Color(rgb: w.layout.theme.muted))
  }
}
