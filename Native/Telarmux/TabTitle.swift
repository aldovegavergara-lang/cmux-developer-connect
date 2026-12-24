import AppKit
import SwiftUI

// Only the compositor moves the long label. No timer, repeated text measurement
// or frame-by-frame updates to the terminal view.
private struct ScrollingLabel: NSViewRepresentable {
  let text: NSAttributedString
  let width: CGFloat

  final class Clip: NSView {
    let strip = CALayer()
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidChangeBackingProperties() {
      super.viewDidChangeBackingProperties()
      for line in strip.sublayers ?? [] { line.contentsScale = window?.backingScaleFactor ?? 2 }
    }
  }
  func makeNSView(context: Context) -> Clip {
    let view = Clip()
    view.wantsLayer = true
    view.layer?.masksToBounds = true
    view.layer?.addSublayer(view.strip)
    return view
  }
  func updateNSView(_ view: Clip, context: Context) {
    let strip = view.strip
    if let first = strip.sublayers?.first as? CATextLayer,
      let previous = first.string as? NSAttributedString, previous == text { return }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    defer { CATransaction.commit() }
    strip.sublayers = nil
    let step = width + 32
    for x in [0, step] {
      let label = CATextLayer()
      label.contentsScale = view.window?.backingScaleFactor ?? 2
      label.string = text
      label.frame = CGRect(x: x, y: 0, width: width, height: 17)
      strip.addSublayer(label)
    }
    let loop = CAKeyframeAnimation(keyPath: "transform.translation.x")
    loop.duration = 1.6 + step / 35
    loop.keyTimes = [0, NSNumber(value: 1.6 / loop.duration), 1]
    loop.values = [0, 0, -step]
    loop.repeatCount = .infinity
    strip.add(loop, forKey: "scroll")
  }
}

struct TabTitle: View {
  let title: String
  let scrolling: Bool
  let color: Color
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.controlActiveState) private var activity

  var body: some View {
    let label = NSAttributedString(string: title, attributes: [
      .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(color),
    ])
    let width = ceil(label.size().width) + 1
    let limit: CGFloat = 172
    if scrolling && width > limit && !reduceMotion && activity != .inactive {
      ScrollingLabel(text: label, width: width).frame(width: limit, height: 17)
        .allowsHitTesting(false)
    } else {
      Text(verbatim: title).font(.system(size: 13)).lineLimit(1).frame(maxWidth: limit)
    }
  }
}

struct TitleAnchor: PreferenceKey {
  struct Item {
    let title: String
    let bounds: Anchor<CGRect>
  }
  static var defaultValue: Item? { nil }
  static func reduce(value: inout Item?, nextValue: () -> Item?) { value = nextValue() ?? value }
}

struct TitleTip: View {
  let title: String
  let theme: Theme
  @State private var visible = false
  var body: some View {
    Text(verbatim: title)
      .font(.system(size: 16, weight: .medium)).lineSpacing(3)
      .fixedSize(horizontal: false, vertical: true)
      .foregroundStyle(Color(rgb: theme.foreground))
      .padding(.horizontal, 15).padding(.vertical, 11)
      .background(Color(rgb: theme.chrome), in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme.accent.opacity(0.5)))
      .shadow(color: .black.opacity(0.28), radius: 10, y: 4)
      .opacity(visible ? 1 : 0)
      .task {
        do { try await Task.sleep(for: .milliseconds(320)) } catch { return }
        visible = true
      }
      .accessibilityHidden(true)
  }
}
