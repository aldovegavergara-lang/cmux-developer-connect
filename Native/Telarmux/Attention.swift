import SwiftUI

extension PaneActivity {
  var attentionKey: String { target + "/" + pane.event }
}

extension Workspace {
  var attention: [PaneActivity] {
    let tabs = Set(layout.tabs.map(\.id))
    return panes.compactMap(PaneActivity.init).filter {
      $0.kind != .working && tabs.contains($0.pane.tab)
        && layout.reviewed?[$0.target] != $0.pane.event
    }.sorted {
      (-$0.kind.rawValue, $0.time, $0.target) < (-$1.kind.rawValue, $1.time, $1.target)
    }
  }

  // Only store a validated event marker. Never write to the terminal on dismissal.
  func markRead(_ event: PaneActivity) {
    guard event.kind != .working, panes.contains(where: { $0.identity == event.pane.identity
      && $0.tab == event.pane.tab && $0.event == event.pane.event }) else { return }
    let live = Set(panes.map { $0.tab + "." + $0.identity })
    var reviewed = (layout.reviewed ?? [:]).filter { live.contains($0.key) }
    reviewed[event.target] = event.pane.event
    guard reviewed != layout.reviewed else { return }
    layout.reviewed = reviewed
    store()
  }

  func visit(_ event: PaneActivity) {
    if Alerts.shared.open(event.target, expectedEvent: event.pane.event) {
      lastAttention = event.attentionKey
    } else {
      refresh()
    }
  }

  func showReview(_ link: ReviewLink) {
    guard board.draft == nil && !board.saving else { return }
    (NSApp.delegate as? Delegate)?.restoreStrip()
    board.openReview(link.id)
    if !showingBoard { openBoard() }
  }

  func nextAttention() {
    publishPanes(Pane.list(), revision: nextPaneRevision())
    let items = attention
    guard !items.isEmpty else {
      if let first = board.reviews.first { showReview(first) }
      return
    }
    let next = items.firstIndex { $0.attentionKey == lastAttention }.map { ($0 + 1) % items.count }
    visit(items[next ?? 0])
  }
}

// Keep secondary actions next to the signal. No list is built on each redraw.
struct ReadAction: View {
  let w: Workspace
  let status: PaneActivity?
  var body: some View {
    if let status, status.kind != .working {
      Button { w.markRead(status) } label: {
        Label(L("Mark read"), systemImage: "checkmark")
      }
    }
  }
}
