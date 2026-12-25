import SwiftUI

// Both compact views use the same pane snapshot and event validation as the inbox.
struct SessionIcons: View {
  @ObservedObject var w: Workspace

  var body: some View {
    let activity = SidebarActivity(w.panes)
    let selected = w.showingBoard ? nil : w.currentSpace?.id
    ScrollViewReader { reader in
      ScrollView(showsIndicators: false) {
        LazyVStack(spacing: 4) {
          ForEach(w.layout.groups) { group in
            ForEach(group.spaces) { space in
              icon(space, group.name, activity.status(space.tabs), selected == space.id)
                .id(space.id)
            }
          }
        }.padding(.vertical, 2)
      }
      .onChange(of: selected, initial: true) { _, id in
        if let id { reader.scrollTo(id) }
      }
    }
  }

  static func initials(_ name: String) -> String {
    let parts = name.split(whereSeparator: { $0.isWhitespace })
    if parts.count > 1, let word = parts.first, let a = word.first, let number = parts.last,
      number.count <= 3, number.allSatisfy(\.isNumber)
    {
      return String(a) + number
    }
    if parts.count > 1, let a = parts.first?.first, let b = parts.last?.first {
      return (String(a) + String(b)).uppercased()
    }
    if let word = parts.first, word.count <= 3, word.allSatisfy(\.isUppercase) {
      return String(word)
    }
    return String(name.prefix(2))
  }

  private func icon(_ space: Space, _ group: String, _ status: PaneActivity?, _ selected: Bool)
    -> some View
  {
    let theme = w.layout.theme
    let title = group + " · " + (status.map { w.label($0.pane) + " · " + $0.kind.label } ?? space.name)
    return Button {
      if let status {
        w.visit(status)
      } else if let tab = space.visibleTab {
        (NSApp.delegate as? Delegate)?.restoreStrip()
        w.select(tab)
      }
    } label: {
      Text(verbatim: Self.initials(space.name))
        .font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        .frame(width: 31, height: 31)
        .background(selected ? theme.accent : Color.primary.opacity(0.07), in: Circle())
        .foregroundStyle(Color(rgb: selected ? theme.background : theme.foreground))
        .overlay(alignment: .topTrailing) {
          if let status {
            Image(systemName: status.kind.symbol).font(.system(size: 12, weight: .bold))
              .foregroundStyle(status.kind.color(theme))
              .frame(width: 17, height: 17)
              .background(Color(rgb: theme.chrome), in: Circle())
              .offset(x: 5, y: -4)
          }
        }
        .frame(width: 42, height: 39).contentShape(Rectangle())
    }.buttonStyle(.plain).help(title).accessibilityLabel(Text(verbatim: title))
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

private struct StripHandle: NSViewRepresentable {
  final class Handle: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
  }
  func makeNSView(context: Context) -> Handle { Handle() }
  func updateNSView(_ view: Handle, context: Context) {}
}

struct SessionStrip: View {
  @ObservedObject var w: Workspace
  @ObservedObject var board: TaskBoard
  var restore: () -> Void

  var body: some View {
    let theme = w.layout.theme
    let pending = w.attention
    let count = pending.count + board.reviews.count
    VStack(spacing: 5) {
      Capsule().fill(Color(rgb: theme.muted).opacity(0.65)).frame(width: 19, height: 3)
        .frame(width: 48, height: 18).overlay { StripHandle() }
      Glyph("arrow.up.left.and.arrow.down.right", L("Restore window"), restore)
      // Keep hit targets still when the first alert arrives.
      Glyph(count > 0 ? "bell.badge.fill" : "bell",
        count > 0 ? L("Next attention") + " · " + String(count) : L("All caught up")) {
        if pending.isEmpty { restore() }
        w.nextAttention()
      }.foregroundStyle(pending.first?.kind.color(theme) ?? theme.accent)
        .disabled(count == 0).opacity(count == 0 ? 0.45 : 1)
      SessionIcons(w: w)
    }.padding(.bottom, 6).frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(rgb: theme.chrome))
      .foregroundStyle(Color(rgb: theme.foreground), Color(rgb: theme.muted))
      .clipShape(RoundedRectangle(cornerRadius: 16))
      .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.12)))
  }
}
