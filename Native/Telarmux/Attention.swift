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
    inboxOpen = false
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

struct InboxButton: View {
  @ObservedObject var w: Workspace
  @ObservedObject private var board = Workspace.shared.board
  var compact = false
  var body: some View {
    let items = w.attention
    let count = items.count + board.reviews.count
    Button {
      w.refresh()
      w.inboxOpen.toggle()
    } label: {
      HStack(spacing: 9) {
        Image(systemName: count == 0 ? "bell" : "bell.badge.fill")
          .foregroundStyle(
            items.first?.kind.color(w.layout.theme)
              ?? (count > 0 ? w.layout.theme.accent : .secondary))
        if !compact {
          Text(L("Attention")).fontWeight(.medium)
          Spacer()
          if count > 0 {
            Text(String(count)).font(.caption.bold()).monospacedDigit()
              .padding(.horizontal, 7).padding(.vertical, 2)
              .background(w.layout.theme.accent.opacity(0.14), in: Capsule())
          }
        }
      }.padding(.horizontal, compact ? 8 : 12).frame(height: 32).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(L("Attention")).accessibilityValue(String(count))
      .help(L("Next attention") + "  ⌘J")
      .popover(isPresented: $w.inboxOpen, arrowEdge: .trailing) {
        VStack(spacing: 8) {
          HStack {
            Text(L("Attention")).font(.headline)
            Spacer()
            Button(L("Next attention") + "  ⌘J") { w.nextAttention() }
              .buttonStyle(.plain).font(.caption).disabled(count == 0)
          }
          if count == 0 {
            Text(L("All caught up")).foregroundStyle(.secondary).padding(.vertical)
          } else {
            ScrollView {
              LazyVStack(spacing: 0) {
                ForEach(items, id: \.attentionKey) { item in
                  HStack {
                    Button {
                      w.visit(item)
                    } label: {
                      HStack(spacing: 10) {
                        Image(systemName: item.kind.symbol).frame(width: 18)
                          .foregroundStyle(item.kind.color(w.layout.theme))
                        VStack(alignment: .leading, spacing: 2) {
                          Text(w.label(item.pane)).lineLimit(1).truncationMode(.middle)
                          Text(item.kind.label).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                      }.contentShape(Rectangle())
                    }.help(w.label(item.pane))
                    Button {
                      w.markRead(item)
                    } label: {
                      Image(systemName: "checkmark").frame(width: 26, height: 28).contentShape(
                        Rectangle())
                    }.help(L("Mark read")).accessibilityLabel(L("Mark read"))
                  }.buttonStyle(.plain).frame(height: 46)
                }
                ForEach(board.reviews) { link in
                  Button {
                    w.showReview(link)
                  } label: {
                    HStack(spacing: 10) {
                      Image(systemName: "checklist").frame(width: 18).foregroundStyle(
                        w.layout.theme.accent)
                      VStack(alignment: .leading, spacing: 2) {
                        Text(link.title).lineLimit(1)
                        Text("TM-\(link.id) · " + L("In review")).font(.caption).foregroundStyle(
                          .secondary)
                      }
                      Spacer()
                    }.frame(height: 46).contentShape(Rectangle())
                  }.buttonStyle(.plain).help(link.title).disabled(
                    board.draft != nil || board.saving)
                }
              }
            }.frame(height: CGFloat(min(7, count) * 46))
          }
        }.padding(14).frame(width: 326)
          .background(Color(rgb: w.layout.theme.chrome))
          .foregroundStyle(Color(rgb: w.layout.theme.foreground), Color(rgb: w.layout.theme.muted))
      }
  }
}
