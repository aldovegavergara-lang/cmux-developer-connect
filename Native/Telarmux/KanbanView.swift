import SwiftUI

struct TaskButton: ButtonStyle {
  var primary = false
  @Environment(\.isEnabled) private var enabled
  @Environment(\.colorScheme) private var scheme
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.padding(.horizontal, 12).frame(height: 31)
      .foregroundStyle(primary ? (scheme == .dark ? Color.black : Color.white) : Color.primary)
      .background(
        primary ? Color.accentColor : Color.primary.opacity(0.07),
        in: RoundedRectangle(cornerRadius: 9)
      )
      .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
  }
}

struct BoardButton: View {
  @ObservedObject var w: Workspace
  var compact = false
  var body: some View {
    Button {
      if w.showingBoard { w.focus() } else { w.openBoard() }
    } label: {
      HStack(spacing: 9) {
        Image(systemName: "rectangle.split.3x1").foregroundStyle(w.layout.theme.accent)
        if !compact {
          Text("Kanban").fontWeight(.medium)
          Spacer()
        }
      }.padding(.horizontal, compact ? 8 : 12).frame(height: 32).contentShape(Rectangle())
        .background(
          w.layout.theme.accent.opacity(w.showingBoard ? 0.16 : 0),
          in: RoundedRectangle(cornerRadius: 9))
    }.buttonStyle(.plain).accessibilityLabel("Kanban").help("Kanban")
  }
}

struct BoardRail: View {
  @ObservedObject var w: Workspace
  var body: some View {
    let activity = SidebarActivity(w.panes)
    VStack(spacing: 8) {
      InboxButton(w: w, compact: true)
      BoardButton(w: w, compact: true)
      ScrollView(showsIndicators: false) {
        ForEach(w.layout.groups) { group in
          ForEach(group.spaces) { space in
            let status = activity.status(space.tabs)
            Button {
              if let status {
                Alerts.shared.open(status.target)
              } else if let tab = space.visibleTab {
                w.select(tab)
              }
            } label: {
              Text(String(space.name.prefix(2))).font(.system(size: 11, weight: .semibold))
                .frame(width: 31, height: 31)
                .background(
                  w.layout.theme.accent.opacity(
                    w.currentSpace?.id == space.id && !w.showingBoard ? 0.23 : 0.05), in: Circle()
                )
                .overlay(alignment: .topTrailing) {
                  if let status {
                    Circle().fill(status.kind.color(w.layout.theme)).frame(width: 7, height: 7)
                  }
                }
            }.buttonStyle(.plain).help(group.name + " · " + space.name).accessibilityLabel(
              space.name)
          }
        }
      }
      Glyph("plus", L("New session")) { w.newSession() }
    }.padding(.vertical, 7).frame(width: 44).background(
      .primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
  }
}

let laneTitles = [L("Todo"), L("In progress"), L("In review"), L("Completed")]
let priorities = [L("Low"), L("Medium"), L("High")]
let laneColors: [Color] = [.secondary, .orange, .purple, .teal]

// Drag stays inside the board. Nothing is exported to the system pasteboard.
// Geometry is used only on release. Pointer updates only redraw the floating label.
@MainActor final class BoardGeometry: ObservableObject {
  var lanes = [Int: CGRect]()
  var cards = [Int: CGRect]()
  @Published var preview: (String, CGPoint)?
  func destination(_ point: CGPoint, excluding id: Int, rows: [BoardTask]) -> (Int, Int?)? {
    guard let stage = lanes.first(where: { $0.value.contains(point) })?.key else { return nil }
    let before = rows.first { row in
      guard row.stage == stage, row.id != id, let box = cards[row.id] else { return false }
      return point.y < box.midY
    }
    return (stage, before?.id)
  }
}

private struct MovingTitle: View {
  @ObservedObject var geometry: BoardGeometry
  var body: some View {
    if let (title, point) = geometry.preview {
      Text(title).lineLimit(1).fontWeight(.semibold).padding(10).frame(maxWidth: 205)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .shadow(radius: 5).position(x: point.x, y: point.y - 18)
    }
  }
}

struct KanbanView: View {
  @ObservedObject var w: Workspace
  @ObservedObject var board: TaskBoard
  @State private var query = ""
  @State private var filter = "*"
  @State private var timeline = false
  @State private var geometry = BoardGeometry()
  var body: some View {
    let labels = Dictionary(
      w.panes.map { ($0.identity, w.label($0)) }, uniquingKeysWith: { first, _ in first })
    let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let rows = board.cards.filter { $0.matches(text, filter, label: labels[$0.pane] ?? "") }
    VStack(spacing: 12) {
      header
      toolbar
      if !board.message.isEmpty && board.draft == nil {
        HStack {
          Text(board.message).foregroundStyle(.orange)
          Glyph("arrow.clockwise", L("Update")) {
            board.message = ""
            board.refresh()
          }
        }
      }
      GeometryReader { proxy in
        let width = max(182, (proxy.size.width - 30) / 4)
        ScrollView(.horizontal) {
          HStack(spacing: 10) {
            ForEach(0..<4, id: \.self) { stage in
              lane(stage, rows.filter { $0.stage == stage }, labels)
                .frame(width: width, height: proxy.size.height)
            }
          }
        }
      }
      if timeline { TaskTimeline(cards: rows, edit: board.edit).frame(maxHeight: 240) }
    }.padding(15).frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(rgb: w.layout.theme.background))
      .coordinateSpace(name: "kanban")
      .overlay { MovingTitle(geometry: geometry).allowsHitTesting(false) }
      .disabled(board.draft != nil || board.saving)
      .overlay(alignment: .trailing) {
        if let draft = board.draft {
          ZStack(alignment: .trailing) {
            Color.black.opacity(0.24).contentShape(Rectangle()).onTapGesture {}
            TaskEditor(w: w, board: board, original: draft).id(draft.id)
              .frame(width: 360).background(Color(rgb: w.layout.theme.chrome))
              .shadow(color: .black.opacity(0.2), radius: 16)
          }
        }
      }
      .accentColor(w.layout.theme.accent)
      .environment(\.colorScheme, w.layout.theme.light ? .light : .dark)
      .onAppear { board.appear() }
      .onChange(of: board.cards) { old, new in
        if new.count == old.count + 1, let saved = new.max(by: { $0.id < $1.id }),
          !saved.matches(query, filter, label: labels[saved.pane] ?? "")
        {
          query = ""
          filter = "*"
        }
      }
      .onDisappear { board.disappear() }
      .task(id: board.nextCheck) {
        while let deadline = board.nextCheck {
          let remaining = deadline - Date.now.timeIntervalSince1970
          let delay = remaining > 0 ? min(remaining + 0.5, 86400) : 30
          do { try await Task.sleep(for: .seconds(delay)) } catch { return }
          board.refresh()
        }
      }
  }

  private var header: some View {
    let done = board.cards.filter { $0.stage == 3 }.count
    let total = board.cards.count
    let ratio = Double(done) / Double(max(1, total))
    return HStack(spacing: 12) {
      Text("Kanban").font(.title2.bold())
      Button {
        w.focus()
      } label: {
        Label(L("Back to terminal"), systemImage: "terminal")
      }.buttonStyle(TaskButton())
      Spacer()
      TaskQueue(w: w, board: board)
      if let undo = board.undo {
        Glyph("arrow.uturn.backward", L("Undo")) { board.commit(undo, reversing: true) }
      }
      VStack(spacing: 5) {
        HStack {
          Text("\(done)/\(total) · " + L("Tasks")).foregroundStyle(.secondary)
          Spacer()
          Text(ratio.formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(
            w.layout.theme.accent)
        }.font(.caption.weight(.medium))
        ProgressView(value: ratio).controlSize(.small)
      }.frame(maxWidth: 185)
    }
  }
  private var toolbar: some View {
    HStack(spacing: 8) {
      HStack {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField(L("Search tasks"), text: $query).textFieldStyle(.plain)
        if !query.isEmpty {
          Button {
            query = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.buttonStyle(.plain)
        }
      }.padding(.horizontal, 10).frame(minWidth: 85, maxWidth: 290, minHeight: 31)
        .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
      Picker(L("Session"), selection: $filter) {
        Text(L("All sessions")).tag("*")
        Text(L("No session")).tag("")
        ForEach(w.panes, id: \.identity) { p in Text(w.label(p)).tag(p.identity) }
        if filter != "*" && filter != "" && !w.panes.contains(where: { $0.identity == filter }) {
          Text(L("Unavailable")).tag(filter)
        }
      }.labelsHidden().frame(maxWidth: 170)
      Spacer(minLength: 0)
      Button {
        timeline.toggle()
      } label: {
        Label(L("Timeline"), systemImage: "chart.bar.xaxis")
      }
      .foregroundStyle(timeline ? w.layout.theme.accent : Color.primary)
      Button {
        board.add(0)
      } label: {
        Label(L("New task"), systemImage: "plus").fontWeight(.semibold)
      }
      .buttonStyle(TaskButton(primary: true))
    }.controlSize(.large).lineLimit(1)
  }
  private func lane(_ stage: Int, _ rows: [BoardTask], _ labels: [String: String]) -> some View {
    VStack(spacing: 5) {
      HStack(spacing: 6) {
        Circle().fill(laneColors[stage]).frame(width: 8, height: 8)
        Text(laneTitles[stage]).fontWeight(.semibold).lineLimit(1)
        Text(String(rows.count)).font(.caption).foregroundStyle(.secondary)
        Spacer(minLength: 0)
        Glyph("plus", L("Add task") + " · " + laneTitles[stage]) { board.add(stage) }
      }.padding(.horizontal, 6).padding(.top, 4)
      ScrollView {
        LazyVStack(spacing: 9) {
          ForEach(rows) { row in
            tile(row, labels[row.pane])
              .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named("kanban"))
              } action: { rect in
                geometry.cards[row.id] = rect
              }
              .onDisappear { geometry.cards.removeValue(forKey: row.id) }
              .simultaneousGesture(
                DragGesture(minimumDistance: 5, coordinateSpace: .named("kanban"))
                  .onChanged { drag in
                    if !row.pending { geometry.preview = (row.title, drag.location) }
                  }
                  .onEnded { drag in
                    geometry.preview = nil
                    guard !row.pending,
                      let (stage, before) = geometry.destination(
                        drag.location, excluding: row.id, rows: board.cards)
                    else { return }
                    board.drop(row.id, stage: stage, before: before)
                  })
          }
          Button {
            board.add(stage)
          } label: {
            Label(L("Add task"), systemImage: "plus").foregroundStyle(.secondary)
              .frame(maxWidth: .infinity).frame(height: 32).contentShape(Rectangle())
          }.buttonStyle(.plain)
        }.padding(.bottom, 8)
      }
    }.padding(8).frame(maxHeight: .infinity)
      .background(
        .primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14)
      )
      .contentShape(Rectangle())
      .onGeometryChange(for: CGRect.self) { proxy in
        proxy.frame(in: .named("kanban"))
      } action: { rect in
        geometry.lanes[stage] = rect
      }
  }

  private func tile(_ row: BoardTask, _ label: String?) -> some View {
    let color = [Color.blue, .orange, .red][row.priority]
    return VStack(alignment: .leading, spacing: 10) {
      Button {
        board.edit(row)
      } label: {
        VStack(alignment: .leading, spacing: 8) {
          HStack {
            Text(row.number).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Spacer()
            Text(priorities[row.priority]).font(.caption.bold()).foregroundStyle(color)
              .padding(.horizontal, 7).padding(.vertical, 3).background(
                color.opacity(0.13), in: Capsule())
          }
          Text(row.title).fontWeight(.semibold).lineLimit(3).fixedSize(
            horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
      }.buttonStyle(.plain)
      if !row.pane.isEmpty {
        Button {
          if let p = w.panes.first(where: { $0.identity == row.pane && $0.tab == row.tab }) {
            w.reveal(p)
          }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "terminal").foregroundStyle(w.layout.theme.accent)
            Text(label ?? L("Unavailable")).lineLimit(1)
          }.font(.callout)
        }.buttonStyle(.plain).disabled(label == nil)
      }
      if row.pending || !row.state.isEmpty && row.state != "done" {
        Text(
          L(
            ["queued", "started", "expired", "revoked", "cancelled"].contains(row.state)
              ? row.state : "Agent unavailable")
        ).foregroundStyle(.secondary).font(.caption)
      }
      if row.due != nil || !row.steps.isEmpty || !row.comments.isEmpty || !row.result.isEmpty {
        HStack(spacing: 6) {
          if let n = row.due, let date = BoardTask.date(n) {
            Label(date.formatted(.dateTime.day().month(.abbreviated)), systemImage: "calendar")
              .foregroundStyle(
                row.stage != 3 && n < BoardTask.day(.now) ? Color.red : Color.secondary)
          }
          Spacer(minLength: 0)
          if !row.steps.isEmpty { Label(row.progress, systemImage: "checklist") }
          if !row.comments.isEmpty || !row.result.isEmpty {
            Label(
              String(row.comments.count + (row.result.isEmpty ? 0 : 1)), systemImage: "bubble.left")
          }
        }.font(.caption).foregroundStyle(.secondary).labelStyle(.titleAndIcon)
      }
    }.padding(12).background(
      w.layout.theme.light ? Color.white : Color.primary.opacity(0.066),
      in: RoundedRectangle(cornerRadius: 12)
    ).contentShape(Rectangle())
      .contextMenu {
        Button(L("Edit")) { board.edit(row) }
        ForEach(0..<4, id: \.self) { i in
          Button(laneTitles[i]) { board.move(row, to: i) }.disabled(i == row.stage || row.pending)
        }
      }
  }
}

private struct TaskQueue: View {
  @ObservedObject var w: Workspace
  @ObservedObject var board: TaskBoard
  @State private var expanded = false

  var body: some View {
    let items = board.queue
    if !items.isEmpty {
      Button {
        expanded.toggle()
      } label: {
        Label(L("Queue") + " · " + String(items.count), systemImage: "list.number")
          .lineLimit(1).fixedSize()
      }.buttonStyle(TaskButton())
        .popover(isPresented: $expanded) {
          ScrollView {
            LazyVStack(spacing: 0) {
              ForEach(items) { item in
                let pane = w.panes.first { $0.identity == item.pane && $0.tab == item.tab }
                HStack {
                  Button {
                    expanded = false
                    board.edit(item)
                  } label: {
                    VStack(alignment: .leading, spacing: 3) {
                      Text(item.title).lineLimit(1)
                      Text((pane.map(w.label) ?? L("Unavailable")) + " · " + L(item.state))
                        .lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                  }.buttonStyle(.plain).help(item.title)
                  if item.state == "queued" {
                    Glyph("xmark", L("Cancel request")) {
                      board.commit(BoardRequest(op: "cancel", card: item))
                    }
                  }
                }.frame(height: 46)
              }
            }
          }.frame(width: 285, height: CGFloat(min(items.count, 7) * 46)).padding(12)
        }
        .onDisappear { expanded = false }
    }
  }
}
