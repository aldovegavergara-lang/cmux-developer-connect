import SwiftUI

struct BoardTask: Identifiable, Codable, Sendable, Equatable {
  struct Step: Codable, Sendable, Equatable {
    var text: String
    var done = false
  }
  var id = 0, rev = 0
  var title = "", detail = "", tab = "", pane = ""
  var stage = 0, priority = 1
  var rank = 0.0
  var start: Int?, due: Int?
  var steps = [Step]()
  var comments = [String]()
  var state = "", result = ""
  var pending: Bool { state == "queued" || state == "started" }
  var number: String { "TM-\(id)" }
  var progress: String { "\(steps.filter(\.done).count)/\(steps.count)" }

  // Calendar dates are independent of time zone and DST.
  static var calendar: Calendar { Calendar(identifier: .gregorian) }
  static func day(_ d: Date) -> Int {
    let c = calendar.dateComponents([.year, .month, .day], from: d)
    return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
  }
  static func date(_ d: Int) -> Date? {
    calendar.date(from: DateComponents(year: d / 10000, month: d / 100 % 100, day: d % 100))
  }
  func matches(_ query: String, _ filter: String, label: String) -> Bool {
    if filter != "*" && filter != pane { return false }
    if query.isEmpty { return true }
    func hit(_ s: String) -> Bool { s.localizedStandardContains(query) }
    return hit(title) || hit(number) || hit(label) || hit(detail) || hit(result)
      || comments.contains(where: hit) || steps.contains { hit($0.text) }
  }
}

struct BoardRequest: Encodable, Sendable {
  var op: String
  var card: BoardTask?
  var cap = ""
  var generation: Int?
  struct Response: Decodable, Sendable {
    var cards: [BoardTask]?
    var card: BoardTask?
    var error: String?
  }
  func execute() -> Response {
    guard let data = try? JSONEncoder().encode(self), data.count <= 131072,
      let result = run(helper, ["board", "kanban"], input: data),
      let response = try? JSONDecoder().decode(Response.self, from: Data(result.utf8))
    else { return Response(error: "storage") }
    return response
  }
}

@MainActor final class TaskBoard: ObservableObject {
  @Published private(set) var cards = [BoardTask]()
  @Published var draft: BoardTask?
  @Published var message = ""
  @Published private(set) var saving = false
  @Published private(set) var undo: BoardRequest?
  private var writes = 0
  private var visible = false, loading = false, again = false
  func appear() {
    visible = true
    refresh()
  }
  func disappear() {
    visible = false
    cards = []
    undo = nil
  }
  func refresh() {
    guard visible else { return }
    if saving || loading {
      again = true
      return
    }
    loading = true
    let before = writes
    Task {
      let result = await Task.detached { BoardRequest(op: "list").execute() }.value
      loading = false
      if before == writes && !saving && visible {
        if let rows = result.cards { set(rows) } else { message = L("Board error") }
      }
      drain()
    }
  }
  private func drain() {
    if again && !saving && !loading {
      again = false
      refresh()
    }
  }
  private func set(_ rows: [BoardTask]) {
    let sorted = rows.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
    if cards != sorted { cards = sorted }
  }
  func edit(_ card: BoardTask) {
    draft = card
    message = ""
  }
  func add(_ stage: Int) {
    edit(BoardTask(stage: stage, rank: (cards.last?.rank ?? 0) + 1))
  }
  @discardableResult func drop(_ id: Int, stage: Int, before: Int? = nil) -> Bool {
    guard !saving, draft == nil, (0...3).contains(stage),
      let row = cards.first(where: { $0.id == id }), !row.pending
    else { return false }
    move(row, to: stage, before: before)
    return true
  }
  func move(_ card: BoardTask, to stage: Int, before next: Int? = nil) {
    guard !card.pending, next != card.id else { return }
    let lane = cards.filter { $0.stage == stage && $0.id != card.id }
    let i = lane.firstIndex { $0.id == next } ?? lane.count
    var row = card
    row.stage = stage
    let low = i == 0 ? (lane.first?.rank ?? 1) - 2 : lane[i - 1].rank
    let high = i == lane.count ? low + 2 : lane[i].rank
    row.rank = (low + high) / 2
    if row != card { commit(BoardRequest(op: "save", card: row)) }
  }
  func commit(_ req: BoardRequest, reversing: Bool = false) {
    guard !saving, let input = req.card else { return }
    let old = cards.first { $0.id == input.id }
    if loading { again = true }
    writes += 1
    saving = true
    message = ""
    Task {
      let result = await Task.detached { req.execute() }.value
      saving = false
      if let error = result.error {
        switch error {
        case "changed", "busy": message = L("Task changed")
        case "unavailable": message = L("Agent unavailable")
        case "length": message = L("Task length")
        case "invalid": message = L("Task invalid")
        default: message = L("Board error")
        }
        refresh()
        return
      }
      draft = nil
      undo = nil
      if visible {
        var updated = cards.filter { $0.id != input.id }
        if let saved = result.card {
          updated.append(saved)
          if !reversing && req.op == "save" {
            if var prior = old {
              prior.rev = saved.rev
              undo = BoardRequest(op: "save", card: prior)
            } else {
              undo = BoardRequest(op: "delete", card: saved)
            }
          }
        } else if req.op == "delete" && !reversing {
          undo = BoardRequest(op: "restore", card: input)
        }
        set(updated)
      }
      drain()
    }
  }
}
