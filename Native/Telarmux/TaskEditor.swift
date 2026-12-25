import SwiftUI

struct TaskEditor: View {
  @ObservedObject var w: Workspace
  @ObservedObject var board: TaskBoard
  let original: BoardTask
  @State private var card: BoardTask
  @State private var step = ""
  @State private var comment = ""
  @FocusState private var titleFocus: Bool
  init(w: Workspace, board: TaskBoard, original: BoardTask) {
    self.w = w
    self.board = board
    self.original = original
    _card = State(initialValue: original)
  }
  private var pane: Pane? {
    w.panes.first { $0.identity == card.pane && $0.tab == card.tab }
  }
  private var invalidDates: Bool {
    if let a = card.start, let b = card.due { return a > b }
    return false
  }
  private var unchanged: Bool { card == original && step.isEmpty && comment.isEmpty }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(card.id == 0 ? L("New task") : card.number).font(.headline)
        Spacer()
        if let pane {
          Button {
            w.reveal(pane)
          } label: {
            Label(L("Terminal"), systemImage: "terminal")
          }.buttonStyle(TaskButton())
        }
        Glyph("xmark", L("Cancel")) { close() }
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          fields.disabled(card.pending)
          assignment
          lists.disabled(card.pending)
        }.padding(3).frame(maxWidth: .infinity, alignment: .leading)
      }
      if invalidDates { Text(L("Date order")).foregroundStyle(.orange) }
      if !board.message.isEmpty { Text(board.message).foregroundStyle(.orange) }
      HStack {
        if card.id != 0 && !card.pending {
          Glyph("trash", L("Remove")) { board.commit(BoardRequest(op: "delete", card: original)) }
        }
        Spacer()
        Button(L("Cancel")) { close() }.keyboardShortcut(.cancelAction)
        if !card.pending {
          Button(L("Save")) {
            addStep()
            addComment()
            card.title = card.title.trimmingCharacters(in: .whitespacesAndNewlines)
            board.commit(BoardRequest(op: "save", card: card))
          }.buttonStyle(TaskButton(primary: true)).keyboardShortcut("s", modifiers: .command)
            .disabled(
              invalidDates || card.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }.controlSize(.large).buttonStyle(TaskButton())
    }.padding(18).disabled(board.saving)
      .onAppear { titleFocus = card.id == 0 }
      .onDisappear {
        if board.draft != nil && !unchanged && !board.saving {
          addStep()
          addComment()
          board.draft = card
        }
      }
      .onChange(of: board.cards) { _, rows in
        if original.pending, let current = rows.first(where: { $0.id == original.id }),
          current != original
        {
          board.draft = current
          card = current
        }
      }
  }

  private func close() {
    board.draft = nil
    board.message = ""
  }
  private var fields: some View {
    SwiftUI.Group {
      TextField(L("Task"), text: $card.title, axis: .vertical).font(.headline).lineLimit(1...3)
        .focused($titleFocus)
      HStack {
        picker(L("Status"), $card.stage, laneTitles)
        picker(L("Priority"), $card.priority, priorities)
      }
      VStack(alignment: .leading, spacing: 5) {
        Text(L("Session")).font(.caption).foregroundStyle(.secondary)
        Picker(
          L("Session"),
          selection: Binding(
            get: { card.pane },
            set: { id in
              card.pane = id
              card.tab = w.panes.first { $0.identity == id }?.tab ?? ""
            })
        ) {
          Text(L("No session")).tag("")
          ForEach(w.panes, id: \.identity) { p in
            let client = w.agents.first(where: { $0.id == p.identity })?.name ?? p.clientName
            Text(w.label(p) + (client.map { " · " + $0 } ?? "")).tag(p.identity)
          }
          if !card.pane.isEmpty && pane == nil { Text(L("Unavailable")).tag(card.pane) }
        }.labelsHidden()
      }
      HStack {
        dateField(L("Start"), $card.start)
        dateField(L("Due"), $card.due)
      }
      TextField(L("Description"), text: $card.detail, axis: .vertical).lineLimit(3...12)
    }.controlSize(.large)
  }
  private func picker(_ key: String, _ value: Binding<Int>, _ options: [String]) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(key).font(.caption).foregroundStyle(.secondary)
      Picker(key, selection: value) {
        ForEach(options.indices, id: \.self) { i in Text(options[i]).tag(i) }
      }.labelsHidden()
    }
  }
  private func dateField(_ key: String, _ value: Binding<Int?>) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(key).font(.caption).foregroundStyle(.secondary)
      if let day = value.wrappedValue {
        HStack(spacing: 1) {
          DatePicker(
            key,
            selection: Binding(
              get: { BoardTask.date(day) ?? .now },
              set: { value.wrappedValue = BoardTask.day($0) }), displayedComponents: .date
          )
          .labelsHidden().controlSize(.regular)
          Glyph("xmark", L("Remove") + " · " + key) { value.wrappedValue = nil }
        }
      } else {
        Button {
          value.wrappedValue = BoardTask.day(.now)
        } label: {
          Label(key, systemImage: "calendar.badge.plus").frame(maxWidth: .infinity)
        }.buttonStyle(TaskButton())
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var assignment: some View {
    if card.pending {
      HStack {
        Text(L(card.state))
        Spacer()
        Button(L("Cancel request")) { board.commit(BoardRequest(op: "cancel", card: original)) }
      }
    } else if !card.result.isEmpty {
      Text(L("Agent reply")).bold()
      Text(card.result).textSelection(.enabled)
    } else if let pane, let a = w.agents.first(where: { $0.id == pane.identity }), card.stage != 3 {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(a.name + " · " + L(a.state)).fontWeight(.medium)
          Spacer()
          Glyph("arrow.clockwise", L("Update")) { w.refresh() }
        }
        Text(a.limits).font(.callout)
        Text(L("Task scope")).font(.caption).foregroundStyle(.secondary)
        VStack(spacing: 5) {
          ForEach(["send", "enqueue"], id: \.self) { op in
            Menu(op == "send" ? L("Send to agent") : L("Enqueue")) {
              ForEach(a.cap.split(separator: ",").map(String.init), id: \.self) { cap in
                Button(cap) {
                  board.commit(
                    BoardRequest(op: op, card: original, cap: cap, generation: a.generation))
                }
              }
            }.disabled(
              !unchanged || card.id == 0 || !board.cards.contains(card) || a.state == "paused")
          }
        }
      }.padding(10).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }
  }
  private var lists: some View {
    SwiftUI.Group {
      Text(L("Subtasks") + "  " + card.progress).fontWeight(.semibold)
      ForEach(card.steps.indices, id: \.self) { i in
        HStack {
          Toggle(
            "",
            isOn: Binding(
              get: { card.steps.indices.contains(i) && card.steps[i].done },
              set: { if card.steps.indices.contains(i) { card.steps[i].done = $0 } })
          ).labelsHidden()
          Text(card.steps[i].text).strikethrough(card.steps[i].done)
          Spacer()
          Glyph("xmark", L("Remove")) { card.steps.remove(at: i) }
        }
      }
      HStack {
        TextField(L("Add step"), text: $step).onSubmit(addStep)
        Glyph("plus", L("Add step"), addStep)
      }
      Text(L("Comments")).fontWeight(.semibold)
      ForEach(card.comments.indices, id: \.self) { i in
        HStack {
          Text(card.comments[i]).textSelection(.enabled)
          Spacer()
          Glyph("xmark", L("Remove")) { card.comments.remove(at: i) }
        }
      }
      HStack {
        TextField(L("Add comment"), text: $comment).onSubmit(addComment)
        Glyph("plus", L("Add comment"), addComment)
      }
    }
  }
  private func addStep() {
    let text = step.trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.isEmpty { card.steps.append(.init(text: text)) }
    step = ""
  }
  private func addComment() {
    let text = comment.trimmingCharacters(in: .whitespacesAndNewlines)
    if !text.isEmpty { card.comments.append(text) }
    comment = ""
  }
}

struct TaskTimeline: View {
  let cards: [BoardTask]
  let edit: (BoardTask) -> Void
  @State private var shift = 0
  var body: some View {
    let today = BoardTask.day(.now)
    let days = (0..<14).compactMap { i in
      BoardTask.calendar.date(byAdding: .day, value: shift + i - 4, to: .now).map(BoardTask.day)
    }
    VStack(spacing: 6) {
      HStack {
        Text(L("Timeline")).bold()
        if let first = days.first.flatMap(BoardTask.date),
          let last = days.last.flatMap(BoardTask.date)
        {
          Text(
            first.formatted(.dateTime.day().month(.abbreviated)) + " – "
              + last.formatted(.dateTime.day().month(.abbreviated).year())
          ).font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Glyph("chevron.left", L("Previous week")) { shift -= 7 }
        Button(L("Today")) { shift = 0 }.buttonStyle(.plain)
        Glyph("chevron.right", L("Next week")) { shift += 7 }
      }
      HStack(spacing: 0) {
        Color.clear.frame(width: 170, height: 1)
        ForEach(days, id: \.self) { day in
          Text(String(day % 100)).font(.caption).frame(maxWidth: .infinity)
            .foregroundStyle(day == today ? Color.accentColor : Color.secondary)
            .help(BoardTask.date(day)?.formatted(date: .abbreviated, time: .omitted) ?? "")
        }
      }
      ScrollView {
        LazyVStack(spacing: 5) {
          ForEach(cards) { row in
            if let start = row.start ?? row.due, let end = row.due ?? row.start,
              let a = days.firstIndex(where: { $0 >= start }),
              let b = days.lastIndex(where: { $0 <= end })
            {
              Button {
                edit(row)
              } label: {
                HStack(spacing: 0) {
                  Text(row.title).lineLimit(1).frame(width: 170, alignment: .leading)
                  GeometryReader { proxy in
                    let unit = proxy.size.width / 14
                    Capsule().fill(laneColors[row.stage]).frame(
                      width: unit * CGFloat(b - a + 1), height: 10
                    )
                    .offset(x: CGFloat(a) * unit, y: 4)
                  }
                }.frame(height: 19).contentShape(Rectangle())
              }.buttonStyle(.plain)
            }
          }
        }
      }
    }.padding(10).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 13))
  }
}
