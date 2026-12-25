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

// Keep the icon under the pointer while the label expands inward.
private struct ToolbarAction: View {
  let icon: String
  let title: String
  let shortcut: String
  let leading: Bool
  let backdrop: Color
  let action: () -> Void
  @State private var hovering = false
  @State private var expanded = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(_ icon: String, _ title: String, _ shortcut: String = "", leading: Bool = false,
    backdrop: Color = .clear, action: @escaping () -> Void) {
    self.icon = icon
    self.title = title
    self.shortcut = shortcut
    self.leading = leading
    self.backdrop = backdrop
    self.action = action
  }

  var body: some View {
    Button {
      hovering = false
      expanded = false
      action()
    } label: {
      HStack(spacing: 0) {
        if leading { symbol }
        if expanded {
          HStack(spacing: 8) {
            Text(verbatim: title).font(.system(size: 13, weight: .medium))
            if !shortcut.isEmpty {
              Text(verbatim: shortcut).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
          }.lineLimit(1).minimumScaleFactor(0.8).padding(leading ? .trailing : .leading, 10)
            .transition(.opacity)
        }
        if !leading { symbol }
      }
      .background(.primary.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8))
      .background(expanded ? backdrop : .clear, in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(verbatim: title))
    .onHover { hovering = $0 }
    .task(id: hovering) {
      if hovering {
        do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
      }
      withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { expanded = hovering }
    }
  }

  private var symbol: some View {
    Image(systemName: icon).frame(width: 30, height: 30)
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
    let activity = SidebarActivity(w.panes, reviewed: w.layout.reviewed)
    VStack(spacing: 0) {
      BoardButton(w: w, board: w.board).padding(.horizontal, 8).padding(.top, 7).padding(.bottom, 6)
      ScrollViewReader { reader in
        ScrollView {
          VStack(spacing: 5) {
            ForEach(Array(w.layout.groups.enumerated()), id: \.element.id) { i, g in
              if w.naming == .group(g.id) {
                NameEditor(w, .group(g.id), g.name).id(NameTarget.group(g.id))
              } else { group(g, i, g.folded ? activity.status(g.spaces.flatMap(\.tabs)) : nil) }
              if w.naming == .newSession(g.id) {
                NameEditor(w, .newSession(g.id), suggestedName("Terminal", g.spaces.map(\.name))).id(NameTarget.newSession(g.id))
              }
              if !g.folded {
                ForEach(g.spaces) { s in
                  if w.naming == .space(s.id) {
                    NameEditor(w, .space(s.id), s.name).id(NameTarget.space(s.id))
                  } else { row(s, i, activity.status(s.tabs)).id(s.id) }
                }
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
    }.frame(width: 218).padding(.bottom, 42)
  }
  func suggestedName(_ base: String, _ existing: [String]) -> String {
    let names = Set(existing)
    if !names.contains(base) { return base }
    var n = 2
    while names.contains("\(base) \(n)") { n += 1 }
    return "\(base) \(n)"
  }
  func indicator(_ status: PaneActivity) -> some View {
    Button { w.visit(status) } label: {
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
          if g.folded {
            Text("\(g.spaces.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
          }
          Spacer()
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      if let status { indicator(status) }
    }.foregroundStyle(.secondary).padding(.leading, 7).padding(.top, 7)
      .dropDestination(for: String.self) { values, _ in
        guard let id = values.first else { return false }
        w.moveSpace(id, i)
        return true
      }
      .contextMenu {
        ReadAction(w: w, status: status)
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
    let selected = !w.showingBoard && w.currentSpace?.id == s.id
    return HStack(spacing: 0) {
      Button {
        if !selected, let next = s.visibleTab { w.select(next) } else { w.focus() }
      } label: {
        HStack(spacing: 9) {
          Text(verbatim: SessionIcons.initials(s.name))
            .font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.72)
            .frame(width: 24, height: 24)
            .foregroundStyle(selected ? Color(rgb: w.layout.theme.background) : Color.secondary)
            .background(selected ? w.layout.theme.accent : Color.primary.opacity(0.065),
              in: RoundedRectangle(cornerRadius: 7)).accessibilityHidden(true)
          Text(verbatim: s.name).fontWeight(selected ? .semibold : .regular).lineLimit(1).truncationMode(.middle).help(s.name)
          Spacer(minLength: 0)
          if w.canResume(s) {
            Image(systemName: "arrow.clockwise").font(.caption).foregroundStyle(.orange)
              .accessibilityLabel(L("Resume")).help(L("Resume"))
          }
          if !selected && s.tabs.count > 1 { Text("\(s.tabs.count)").font(.caption).foregroundStyle(.secondary) }
        }.padding(.leading, 7).padding(.trailing, status == nil ? 12 : 3)
          .frame(height: 36).contentShape(Rectangle())
      }.buttonStyle(.plain)
      if let status { indicator(status).padding(.trailing, 6) }
    }.background(
      selected ? w.layout.theme.accent.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 9)
    )
      .draggable(s.id)
      .dropDestination(for: String.self) { values, _ in
        guard let id = values.first else { return false }
        w.moveSpace(id, i, s.id)
        return true
      }
      .contextMenu {
        ReadAction(w: w, status: status)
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
  @State private var q = ""
  @State private var index = 0
  @State private var hits = [Hit]()
  @State private var loaded: String?
  private var query: String { q.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var ready: Bool { loaded == query }

  private func step(_ n: Int) {
    if ready && !hits.isEmpty { index = (index + n + hits.count) % hits.count }
  }

  private func matched(_ value: String) -> Text {
    guard !query.isEmpty,
      let range = value.range(of: query, options: [.caseInsensitive, .diacriticInsensitive])
    else { return Text(verbatim: value) }
    var result = AttributedString(value[..<range.lowerBound])
    var mark = AttributedString(value[range])
    mark.foregroundColor = w.layout.theme.accent
    mark.inlinePresentationIntent = .stronglyEmphasized
    result += mark
    result += AttributedString(value[range.upperBound...])
    return Text(result)
  }

  private func row(_ h: Hit, _ i: Int) -> some View {
    Button { if ready { w.jump(h) } } label: {
      HStack(spacing: 10) {
        Image(systemName: h.text.isEmpty ? "terminal" : "text.alignleft")
          .frame(width: 18).foregroundStyle(index == i ? w.layout.theme.accent : .secondary)
        VStack(alignment: .leading, spacing: 3) {
          if h.text.isEmpty {
            matched(h.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
          } else {
            matched(h.text.trimmingCharacters(in: .whitespaces))
              .font(.system(size: 12, design: .monospaced)).lineLimit(2)
            Text(verbatim: h.name).font(.caption).foregroundStyle(.secondary)
              .lineLimit(1).truncationMode(.middle)
          }
        }
        Spacer(minLength: 4)
        if index == i { Image(systemName: "return").foregroundStyle(.secondary) }
      }.padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        .background(index == i ? w.layout.theme.accent.opacity(0.14) : .clear,
          in: RoundedRectangle(cornerRadius: 8))
    }.buttonStyle(.plain).help(h.name)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass").foregroundStyle(w.layout.theme.accent)
        FocusedInput(query: $q, move: step) {
          if ready && hits.indices.contains(index) { w.jump(hits[index]) }
        }.frame(height: 22)
        Button { w.dismissSearch() } label: { Text(verbatim: "esc") }
          .font(.caption).foregroundStyle(.secondary).buttonStyle(.plain)
          .padding(.horizontal, 6).padding(.vertical, 3)
          .background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
          .help(L("Close")).accessibilityLabel(L("Close"))
      }.padding(.horizontal, 16).frame(height: 48)
      Divider().opacity(0.4)
      if ready && hits.isEmpty {
        Label(L("Empty"), systemImage: "magnifyingglass").foregroundStyle(.secondary)
          .frame(height: 76)
      } else {
        ScrollViewReader { reader in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
              let firstLine = hits.first { !$0.text.isEmpty }?.id
              ForEach(Array(hits.enumerated()), id: \.element.id) { i, hit in
                if i == 0 || hit.id == firstLine {
                  Text(hit.text.isEmpty ? L("Sessions") : L("History"))
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .padding(.leading, 10).padding(.top, 6).padding(.bottom, 2)
                }
                row(hit, i).id(hit.id)
              }
            }.padding(7)
          }.onChange(of: index) { _, i in
            if hits.indices.contains(i) { reader.scrollTo(hits[i].id) }
          }.onChange(of: loaded) { _, _ in
            if let first = hits.first { reader.scrollTo(first.id) }
          }
        }.frame(height: listHeight).opacity(ready ? 1 : 0.45)
      }
    }.frame(width: 548)
      .background(Color(rgb: w.layout.theme.chrome), in: RoundedRectangle(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.13)))
      .shadow(color: .black.opacity(0.26), radius: 20, y: 10)
      .task(id: query) {
        let text = query
        if !text.isEmpty { try? await Task.sleep(for: .milliseconds(80)) }
        guard !Task.isCancelled else { return }
        let layout = w.layout
        let job = Task.detached { search(layout, text) }
        let result = await withTaskCancellationHandler(
          operation: { await job.value }, onCancel: { job.cancel() })
        guard !Task.isCancelled else { return }
        index = 0
        hits = result
        loaded = text
      }
  }

  private var listHeight: CGFloat {
    if hits.isEmpty { return 76 }
    let sessions = hits.prefix(while: { $0.text.isEmpty }).count
    let lines = hits.count - sessions
    let headers = sessions > 0 && lines > 0 ? 2 : 1
    return CGFloat(min(322, 15 + headers * 26 + sessions * 35 + lines * 56))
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
      // Keep the compact row above the board’s scroll and drag hit regions.
      titleBar.zIndex(1)
      HStack(spacing: 8) {
        if w.side && !w.compactSidebar {
          Sidebar(w: w).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 15))
        } else {
          BoardRail(w: w)
        }
        VStack(spacing: 0) {
          if w.newShell {
            HStack {
              Image(systemName: "arrow.clockwise")
              Text(L("Fresh shell")).font(.callout).fixedSize(horizontal: false, vertical: true)
              Spacer()
              Glyph("xmark", L("Close")) { w.newShell = false }
            }.padding(.horizontal, 10).padding(.vertical, 4)
          }
          Host().frame(maxWidth: .infinity, maxHeight: .infinity)
        }.frame(minWidth: (w.drawer || w.automations) ? 270 : 320)
          .allowsHitTesting(!w.showingBoard)
          .accessibilityHidden(w.showingBoard)
          .overlay {
            if w.showingBoard { KanbanView(w: w, board: w.board).clipShape(RoundedRectangle(cornerRadius: 15)) }
          }
        if w.drawer {
          Directory(w: w)
        } else if w.automations {
          AutomationDrawer(w: w)
        }
      }
      // The rail is only 44 points wide. Keep the whole expanded button clickable
      // above the terminal without resizing the rail or the underlying shell.
      .overlay(alignment: .bottomLeading) {
        sidebarFooter.padding(.leading, 7).padding(.bottom, 6)
      }
      .padding(.horizontal, 8).padding(.bottom, 8)
    }.background(Color(rgb: w.layout.theme.chrome))
      .foregroundStyle(Color(rgb: w.layout.theme.foreground), Color(rgb: w.layout.theme.muted))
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
      .overlay(alignment: .top) {
        if w.finding {
          ZStack(alignment: .top) {
            Color.black.opacity(0.26).onTapGesture { w.dismissSearch() }
            FinderView(w: w).padding(.top, 6)
          }
        }
      }.ignoresSafeArea().tint(w.layout.theme.accent)
      .onGeometryChange(for: Bool.self) { $0.size.width < 960 } action: { w.narrow = $0 }
      .alert(
        w.error, isPresented: Binding(get: { !w.error.isEmpty }, set: { if !$0 { w.error = "" } })
      ) { Button("OK") {} }
  }
  private var sidebarFooter: some View {
    let rail = !w.side || w.compactSidebar
    let layout = rail
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
      : AnyLayout(HStackLayout(spacing: 0))
    let chrome = Color(rgb: w.layout.theme.chrome)
    return layout {
      ToolbarAction("plus", L("New session"), "⌘N", leading: true, backdrop: chrome) {
        w.newSession()
      }.contextMenu {
        ForEach(w.layout.groups) { project in
          Button(project.name) { w.beginName(.newSession(project.id)) }
        }
      }
      if !rail {
        Spacer(minLength: 0)
        Glyph("folder.badge.plus", L("New group")) { w.beginName(.newGroup) }
        Spacer(minLength: 0)
      }
      ToolbarAction("gearshape", L("Settings"), "⌘,", leading: rail, backdrop: chrome) {
        w.settings.toggle()
      }.popover(isPresented: $w.settings, arrowEdge: .leading) { settings }
    }.frame(width: rail ? nil : 204)
  }

  private var titleBar: some View {
    let showName = !w.narrow && w.side && !w.compactSidebar
    let collaboration = w.agents.isEmpty ? L("Agents") : L("Agents") + " · \(w.agents.count)"
    return HStack(spacing: 8) {
      HStack(spacing: 4) {
        if showName {
          Text("Telarmux").font(.system(size: 14, weight: .semibold)).fixedSize()
            .padding(.trailing, 8)
        }
        ToolbarAction("sidebar.left", L("Sidebar"), "⌘B", leading: true) {
          w.toggleSidebar()
        }
        ToolbarAction("pip.enter", L("Sessions only"), leading: true) {
          (NSApp.delegate as? Delegate)?.toggleStrip()
        }
      }.padding(.leading, 84).padding(.trailing, 6)
        .frame(minWidth: showName ? 226 : 150, alignment: .leading).fixedSize()
      if w.showingBoard {
        Spacer()
      } else {
        tabs
      }
      HStack(spacing: 4) {
        if !w.showingBoard, let item = w.resumable(w.active) {
          ResumeButton(w: w, item: item)
        }
        ToolbarAction("magnifyingglass", L("Quick search"), "⌘K") { w.finding = true }
          .accessibilityLabel(L("Search"))
        if !w.showingBoard {
          HStack(spacing: 4) {
            ToolbarAction("macwindow.badge.plus", L("Tab"), "⌘T") { w.addTab() }
            ToolbarAction("rectangle.split.2x1", L("Split"), "⌘D") {
              w.command(["split-window", "-h", "-c", "#{pane_current_path}"])
            }
            ToolbarAction("rectangle.split.1x2", L("Below"), "⇧⌘D") {
              w.command(["split-window", "-v", "-c", "#{pane_current_path}"])
            }
          }.padding(.horizontal, 6)
        }
        ToolbarAction("point.3.connected.trianglepath.dotted", collaboration, "⇧⌘M") {
          w.toggleDirectory()
        }.foregroundStyle(w.drawer ? w.layout.theme.accent : Color.primary)
      }.fixedSize()
    }.padding(.trailing, 12).frame(height: 40)
  }
  private func closeTab(_ tab: Tab, _ title: String) {
    confirm(title) { w.removeTab(tab.id) }
  }

  var tabs: some View {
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
                      .foregroundStyle(t.id == w.active ? w.layout.theme.accent : Color.secondary)
                    TabTitle(title: title, scrolling: t.id == w.active || hoveredTab == t.id,
                      color: Color(rgb: w.layout.theme.foreground))
                  }.padding(.leading, 10).frame(height: 30).contentShape(Rectangle())
                }.buttonStyle(.plain)
                  .accessibilityLabel(Text(verbatim: title))
                  .onHover { inside in
                    if inside { hoveredTab = t.id }
                    else if hoveredTab == t.id { hoveredTab = nil }
                  }
                  .anchorPreference(key: TitleAnchor.self, value: .bounds) { bounds in
                    hoveredTab == t.id ? TitleAnchor.Item(title: title, bounds: bounds) : nil
                  }
                if t.id == w.active {
                  Glyph("xmark", L("Close")) { closeTab(t, title) }.font(.system(size: 10))
                }
              }.padding(.trailing, t.id == w.active ? 0 : 12).frame(height: 30).background(
                t.id == w.active ? w.layout.theme.accent.opacity(0.12) : .clear,
                in: RoundedRectangle(cornerRadius: 8)
              ).id(t.id)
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
                if t.id != w.active {
                  Button(L("Close")) { closeTab(t, title) }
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
        }
      }.onChange(of: w.active, initial: true) { _, id in reader.scrollTo(id) }
        .onChange(of: w.narrow) { reader.scrollTo(w.active) }
        .onChange(of: w.side) { reader.scrollTo(w.active) }
        .onChange(of: w.naming) { _, target in
          if case .tab(let id) = target { reader.scrollTo(id) }
        }
    }.frame(height: 36)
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
