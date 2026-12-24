import SwiftUI

/// AppKit owns terminal focus, so explicitly give the field editor first
/// responder status when the search bar or inline editor appears.
struct FocusedInput: NSViewRepresentable {
  @Binding var query: String
  var placeholder = L("Search")
  var move: ((Int) -> Void)?
  var onBlur: (() -> Void)?
  let submit: () -> Void

  final class Field: NSTextField, NSTextFieldDelegate {
    var input: FocusedInput?
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let window {
        window.makeFirstResponder(self)
        currentEditor()?.selectAll(nil)
      }
    }
    func controlTextDidEndEditing(_ note: Notification) {
      guard let blur = input?.onBlur else { return }
      DispatchQueue.main.async { [weak self] in
        if self?.currentEditor() == nil { blur() }
      }
    }
    func controlTextDidChange(_ note: Notification) { input?.query = stringValue }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool
    {
      guard !textView.hasMarkedText() else { return false }
      switch selector {
      case #selector(NSResponder.moveUp(_:)): input?.move?(-1)
      case #selector(NSResponder.moveDown(_:)): input?.move?(1)
      case #selector(NSResponder.insertNewline(_:)): input?.submit()
      default: return false
      }
      return true
    }
  }
  func makeNSView(context: Context) -> Field {
    let field = Field()
    field.input = self
    field.stringValue = query
    field.placeholderString = placeholder
    field.setAccessibilityLabel(placeholder)
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .systemFont(ofSize: move == nil ? 13 : 14)
    field.cell?.usesSingleLineMode = true
    field.cell?.isScrollable = true
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    field.delegate = field
    field.setContentHuggingPriority(.defaultLow, for: .horizontal)
    return field
  }
  func updateNSView(_ field: Field, context: Context) { field.input = self }
}
