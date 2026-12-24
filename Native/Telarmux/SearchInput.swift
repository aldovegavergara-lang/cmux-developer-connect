import SwiftUI

/// AppKit owns terminal focus, so explicitly give the field editor first
/// responder status as soon as the palette enters that same window.
struct SearchInput: NSViewRepresentable {
  @Binding var query: String
  let move: (Int) -> Void
  let submit: () -> Void

  final class Field: NSTextField, NSTextFieldDelegate {
    var input: SearchInput?
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let window { window.makeFirstResponder(self) }
    }
    func controlTextDidChange(_ note: Notification) { input?.query = stringValue }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool
    {
      guard !textView.hasMarkedText() else { return false }
      switch selector {
      case #selector(NSResponder.moveUp(_:)): input?.move(-1)
      case #selector(NSResponder.moveDown(_:)): input?.move(1)
      case #selector(NSResponder.insertNewline(_:)): input?.submit()
      default: return false
      }
      return true
    }
  }
  func makeNSView(context: Context) -> Field {
    let field = Field()
    field.input = self
    field.placeholderString = L("Search")
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .systemFont(ofSize: 14)
    field.cell?.usesSingleLineMode = true
    field.delegate = field
    field.setContentHuggingPriority(.defaultLow, for: .horizontal)
    return field
  }
  func updateNSView(_ field: Field, context: Context) { field.input = self }
}
