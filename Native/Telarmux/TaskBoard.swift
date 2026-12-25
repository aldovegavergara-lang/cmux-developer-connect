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
  var sequence: Int?
  var queuedUntil: TimeInterval?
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

struct ReviewLink: Decodable, Identifiable, Sendable, Equatable {
  let id: Int
  let title: String
}

struct BoardRequest: Encodable, Sendable {
  var op: String
  var card: BoardTask?
  var cap = ""
  var generation: Int?
  var spaceBefore: Int?

  // Moves, cancellations and handoffs operate on the stored version. Keep
  // the description, subtasks and comments out of these process requests.
  private enum CodingKeys: String, CodingKey { case op, card, cap, generation, spaceBefore }
  private struct Reference: Encodable {
    let id, rev, stage: Int
    let rank: Double
  }
  func encode(to encoder: Encoder) throws {
    var fields = encoder.container(keyedBy: CodingKeys.self)
    try fields.encode(op, forKey: .op)
    if let card {
      if op == "save" || op == "restore" {
        try fields.encode(card, forKey: .card)
      } else {
        try fields.encode(
          Reference(id: card.id, rev: card.rev, stage: card.stage, rank: card.rank),
          forKey: .card)
      }
    }
    if op == "send" || op == "enqueue" {
      try fields.encode(cap, forKey: .cap)
      try fields.encodeIfPresent(generation, forKey: .generation)
    }
    try fields.encodeIfPresent(spaceBefore, forKey: .spaceBefore)
  }
  struct Response: Decodable, Sendable {
    var reviews: [ReviewLink]?
    var cards: [BoardTask]?
    var card: BoardTask?
    var normalized: [Int]?
    var error: String?
  }
  func execute() -> Response {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.withoutEscapingSlashes]
    guard let data = try? encoder.encode(self), data.count <= 131072 else {
      return Response(error: "invalid")
    }
    guard let result = runData(helper, ["board", "kanban"], input: data),
      let response = try? JSONDecoder().decode(Response.self, from: result)
    else { return Response(error: "storage") }
    return response
  }
}

@MainActor final class TaskBoard: ObservableObject {
  @Published private(set) var cards = [BoardTask]()
  // Only a started job (or an older card without a deadline) needs a
  // short fallback. Normal receipts arrive through the Darwin observer.
  var nextCheck: TimeInterval? {
    cards.lazy.filter(\.pending).map { $0.state == "queued" ? ($0.queuedUntil ?? 0) : 0 }.min()
  }
  var queue: [BoardTask] {
    cards.filter(\.pending).sorted {
      ($0.pane, $0.state != "started" ? 1 : 0, $0.sequence ?? $0.id)
        < ($1.pane, $1.state != "started" ? 1 : 0, $1.sequence ?? $1.id)
    }
  }
  @Published var draft: BoardTask?
  @Published var message = ""
  @Published private(set) var saving = false
  @Published private(set) var undo: BoardRequest?
  @Published private(set) var reviews = [ReviewLink]()
  private var fetchingReviews = false, repeatReviews = false
  private var reviewID: Int?
  private var writes = 0

  func refreshReviews() {
    guard !visible else { return }
    guard !fetchingReviews && !saving else {
      repeatReviews = true
      return
    }
    fetchingReviews = true
    repeatReviews = false
    let before = writes
    Task {
      let result = await Task.detached { BoardRequest(op: "reviews").execute() }.value
      fetchingReviews = false
      if !visible, before == writes, let rows = result.reviews, reviews != rows { reviews = rows }
      if repeatReviews { refreshReviews() }
    }
  }

  func openReview(_ id: Int) {
    guard draft == nil && !saving else { return }
    reviewID = id
    if visible { refresh() }
  }

  private var visible = false, loading = false, again = false
  func appear() {
    visible = true
    refresh()
  }
  func disappear() {
    visible = false
    reviewID = nil
    cards = []
    refreshReviews()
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
    let links = rows.filter { $0.stage == 2 && $0.state == "done" }
      .sorted { ($0.sequence ?? 0, $0.id) < ($1.sequence ?? 0, $1.id) }
      .map { ReviewLink(id: $0.id, title: $0.title) }
    if reviews != links { reviews = links }
    if cards != sorted { cards = sorted }
    if let id = reviewID {
      reviewID = nil
      if draft == nil, links.contains(where: { $0.id == id }),
        let match = sorted.first(where: { $0.id == id })
      {
        edit(match)
      }
    }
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
    return move(row, to: stage, before: before)
  }
  @discardableResult func move(_ card: BoardTask, to stage: Int, before next: Int? = nil) -> Bool {
    guard !saving, !card.pending, (0...3).contains(stage), next != card.id else { return false }
    let lane = cards.filter { $0.stage == stage && $0.id != card.id }
    let i: Int
    if let next {
      guard let index = lane.firstIndex(where: { $0.id == next }) else { return false }
      i = index
    } else {
      i = lane.count
    }
    if stage == card.stage
      && cards.lazy.filter({ $0.stage == stage }).prefix(while: { $0.id != card.id }).count == i
    {
      return false
    }
    var row = card
    row.stage = stage
    let low = i == 0 ? (lane.first?.rank ?? 1) - 2 : lane[i - 1].rank
    let high = i == lane.count ? low + 2 : lane[i].rank
    let middle = low / 2 + high / 2
    // Leave space between neighboring ranks. If there is none, let SQLite
    // renumber just this lane before committing the move.
    // Keep a small margin for JSON's decimal round trip.
    let fits = high - low > 16 * max(low.ulp, high.ulp, Double.ulpOfOne) && middle.isFinite
    row.rank = fits ? middle : 0
    commit(BoardRequest(op: "move", card: row, spaceBefore: fits ? nil : (next ?? 0)))
    return true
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
      if !visible { refreshReviews() }
      if let error = result.error {
        switch error {
        case "changed", "busy": message = L("Task changed")
        case "unavailable": message = L("Agent unavailable")
        case "full": message = L("Queue full")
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
        // Mirror the committed rank changes. The old position remains
        // available to undo this move even if the lane had tied ranks.
        var previous = old
        if let order = result.normalized {
          let ranks = Dictionary(
            uniqueKeysWithValues: order.enumerated().map { ($1, Double(2 * $0)) })
          if let rank = ranks[input.id] { previous?.rank = rank }
          for i in updated.indices {
            if let rank = ranks[updated[i].id] {
              updated[i].rank = rank
              updated[i].rev += 1
            }
          }
        }
        if let saved = result.card {
          updated.append(saved)
          if !reversing && (req.op == "save" || req.op == "move") {
            if var prior = previous {
              prior.rev = saved.rev
              undo = BoardRequest(op: req.op, card: prior)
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
