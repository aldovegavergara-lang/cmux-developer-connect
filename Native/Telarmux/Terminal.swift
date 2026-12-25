import AppKit
import GhosttyKit

@MainActor final class Terminal: NSView, @preconcurrency NSTextInputClient {
  static let shared = Terminal(frame: .zero)
  // A single coalesced byte-arrival signal, never a transcript. Suspend the
  // display link when static, wake it before interaction or fresh output.
  private final class Pulse: @unchecked Sendable {
    let signal = DispatchSource.makeUserDataAddSource(queue: .main)
    init() {
      signal.setEventHandler { DispatchQueue.main.async { Terminal.shared.wake() } }
      signal.resume()
    }
  }
  private nonisolated static let pulse = Pulse()
  nonisolated static func signalOutput() { pulse.signal.add(data: 1) }
  private var running = false
  private lazy var idle: DispatchSourceTimer = {
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.setEventHandler { [weak self] in self?.rest() }
    timer.resume()
    return timer
  }()
  var covered = false { didSet { if covered { rest() } else { wake() } } }
  func wake() {
    guard !covered, let surface, window?.occlusionState.contains(.visible) == true else { return }
    if !running {
      running = true
      ghostty_surface_set_occlusion(surface, true)
      ghostty_surface_refresh(surface)
    }
    idle.schedule(deadline: .now() + 0.45, leeway: .milliseconds(100))
  }
  func rest() {
    running = false
    if let surface { ghostty_surface_set_occlusion(surface, false) }
  }
  var app: ghostty_app_t?
  var surface: ghostty_surface_t?
  var closed: (() -> Void)?
  var changed: (() -> Void)?
  private var marked = ""
  private var inserted: String?
  private var translating = false
  override var acceptsFirstResponder: Bool { !covered }

  static func confirmPaste(_ value: String) -> Bool {
    value.unicodeScalars.contains {
      CharacterSet.newlines.contains($0) || CharacterSet.controlCharacters.contains($0)
    }
  }
  static func approvePaste() -> Bool {
    let alert = NSAlert()
    alert.messageText = L("Multiline")
    alert.addButton(withTitle: L("Cancel"))
    alert.addButton(withTitle: L("Paste"))
    return alert.runModal() == .alertSecondButtonReturn
  }
  static func checkedConfig(_ text: String) -> ghostty_config_t? {
    guard let cfg = ghostty_config_new() else { return nil }
    guard ghostty_config_load_string(cfg, text, UInt(text.utf8.count)) else {
      ghostty_config_free(cfg)
      return nil
    }
    ghostty_config_finalize(cfg)
    // Verify the effective policy, including failures that yield defaults.
    var reportTitle = true
    guard ghostty_config_diagnostics_count(cfg) == 0,
      ghostty_config_get(cfg, &reportTitle, "title-report", 12), !reportTitle,
      ["clipboard-read", "clipboard-write"].allSatisfy({ key in
        var value: UnsafePointer<CChar>?
        guard ghostty_config_get(cfg, &value, key, UInt(key.utf8.count)), let value else { return false }
        return String(cString: value) == "deny"
      })
    else {
      ghostty_config_free(cfg)
      return nil
    }
    return cfg
  }
  func start(_ command: String, config: String) -> Bool {
    if app == nil {
      guard ghostty_init(UInt(CommandLine.argc), CommandLine.unsafeArgv) == GHOSTTY_SUCCESS,
        let cfg = Self.checkedConfig(config) else { return false }
      defer { ghostty_config_free(cfg) }
      var runtime = ghostty_runtime_config_s()
      runtime.wakeup_cb = { _ in
        DispatchQueue.main.async { if let app = Terminal.shared.app { ghostty_app_tick(app) } }
      }
      runtime.action_cb = { _, _, action in
        if action.tag == GHOSTTY_ACTION_SET_TITLE, let ptr = action.action.set_title.title {
          let title = String(cString: ptr)
          DispatchQueue.main.async { Workspace.shared.receiveTitle(title) }
          return true
        }
        if action.tag == GHOSTTY_ACTION_OPEN_URL, let p = action.action.open_url.url,
          let s = String(
            data: Data(bytes: p, count: Int(action.action.open_url.len)), encoding: .utf8),
          let url = URL(string: s), ["https", "http"].contains(url.scheme)
        {
          DispatchQueue.main.async { NSWorkspace.shared.open(url) }
          return true
        }
        return false
      }
      runtime.read_clipboard_cb = { _, kind, request, types, count, list in
        MainActor.assumeIsolated {
          guard kind == GHOSTTY_CLIPBOARD_STANDARD, !list, count == 1,
            let type = types?.pointee, String(cString: type) == "text/plain",
            let surface = Terminal.shared.surface else { return GHOSTTY_CLIPBOARD_READ_UNSUPPORTED }
          guard let text = NSPasteboard.general.string(forType: .string) else {
            return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE
          }
          let unsafe = Terminal.confirmPaste(text)
          if unsafe && !Terminal.approvePaste() { return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE }
          guard Terminal.shared.surface == surface else { return GHOSTTY_CLIPBOARD_READ_UNAVAILABLE }
          text.withCString { bytes in
            var item = ghostty_clipboard_content_s(mime: type, data: bytes, len: text.utf8.count)
            withUnsafePointer(to: &item) { ptr in
              var result = ghostty_clipboard_complete_s(contents: ptr, contents_len: 1,
                available: nil, available_len: 0, confirmed: unsafe, remember: false)
              ghostty_surface_complete_clipboard_request(surface, &result, request)
            }
          }
          return GHOSTTY_CLIPBOARD_READ_STARTED
        }
      }
      runtime.confirm_read_clipboard_cb = { _, payload, request, kind in
        MainActor.assumeIsolated {
          guard let surface = Terminal.shared.surface else { return }
          guard kind == GHOSTTY_CLIPBOARD_REQUEST_PASTE, let data = payload?.pointee,
            Terminal.approvePaste() else {
            if Terminal.shared.surface == surface {
              ghostty_surface_deny_clipboard_request(surface, request)
            }
            return
          }
          guard Terminal.shared.surface == surface else { return }
          var result = ghostty_clipboard_complete_s(contents: data.contents,
            contents_len: data.contents_len, available: nil, available_len: 0,
            confirmed: true, remember: false)
          ghostty_surface_complete_clipboard_request(surface, &result, request)
        }
      }
      runtime.write_clipboard_cb = { _, kind, items, count, confirm in
        guard !confirm, kind == GHOSTTY_CLIPBOARD_STANDARD, count > 0,
          let item = items?.pointee, let mime = item.mime, String(cString: mime) == "text/plain",
          let raw = item.data,
          let value = String(bytes: UnsafeRawBufferPointer(start: raw, count: item.len), encoding: .utf8)
        else { return }
        DispatchQueue.main.async {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(value, forType: .string)
        }
      }
      runtime.close_surface_cb = { _, _ in DispatchQueue.main.async { Terminal.shared.closed?() } }
      guard let instance = ghostty_app_new(&runtime, cfg) else { return false }
      app = instance
      ghostty_app_set_focus(app, NSApp.isActive)
    }
    wantsLayer = true
    var opt = ghostty_surface_config_new()
    let ptr = Unmanaged.passUnretained(self).toOpaque()
    opt.platform_tag = GHOSTTY_PLATFORM_MACOS
    opt.platform.macos.nsview = ptr
    opt.userdata = ptr
    _ = Self.pulse
    opt.scale_factor = Double(window?.backingScaleFactor ?? 2)
    surface = command.withCString {
      opt.command = $0
      return ghostty_surface_new(app, &opt)
    }
    guard surface != nil else { return false }
    resize()
    // Ghostty starts a display link even when the surface is born hidden.
    // In that case wake() skipped the idle timer and there is no hide event.
    idle.schedule(deadline: .now() + 0.45)
    window?.makeFirstResponder(self)
    return true
  }
  func setScheme(light: Bool) {
    let scheme = light ? GHOSTTY_COLOR_SCHEME_LIGHT : GHOSTTY_COLOR_SCHEME_DARK
    if let app { ghostty_app_set_color_scheme(app, scheme) }
    if let surface { ghostty_surface_set_color_scheme(surface, scheme) }
  }
  func update(_ text: String, light: Bool) -> Bool {
    guard let app else { return true }  // First launch validates in start().
    guard let cfg = Self.checkedConfig(text) else { return false }
    defer { ghostty_config_free(cfg) }
    setScheme(light: light)
    ghostty_app_update_config(app, cfg)
    if let surface {
      wake()
      ghostty_surface_refresh(surface)
    }
    return true
  }
  func stop() {
    rest()
    if let surface {
      self.surface = nil
      ghostty_surface_free(surface)
    }
  }
  func resize() {
    wake()
    guard let surface, let window, bounds.width > 0, bounds.height > 0 else { return }
    let scale = window.backingScaleFactor
    ghostty_surface_set_content_scale(surface, scale, scale)
    ghostty_surface_set_size(surface, UInt32(bounds.width * scale), UInt32(bounds.height * scale))
    ghostty_surface_refresh(surface)
  }
  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    resize()
  }
  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    resize()
  }
  // Ghostty restarts its display link on focus, even for an occluded window.
  // AppKit may move the first responder while a window is in the background.
  func syncKeyFocus() {
    guard let surface else { return }
    let focused = !covered && window?.isKeyWindow == true && window?.firstResponder === self
    ghostty_surface_set_focus(surface, focused)
    if focused { wake() }
  }
  override func becomeFirstResponder() -> Bool {
    guard !covered else { return false }
    wake()
    if let surface { ghostty_surface_set_focus(surface, window?.isKeyWindow == true) }
    return true
  }
  override func resignFirstResponder() -> Bool {
    if let surface { ghostty_surface_set_focus(surface, false) }
    return true
  }
  func bind(_ name: String) {
    wake()
    if let surface { _ = ghostty_surface_binding_action(surface, name, UInt(name.utf8.count)) }
  }
  @objc func copy(_ sender: Any?) { bind("copy_to_clipboard") }
  @objc func paste(_ sender: Any?) { bind("paste_from_clipboard") }
  @objc override func selectAll(_ sender: Any?) { bind("select_all") }
  func mods(_ e: NSEvent) -> ghostty_input_mods_e {
    var v: UInt32 = 0
    for (flag, m) in [
      (NSEvent.ModifierFlags.shift, GHOSTTY_MODS_SHIFT), (.control, GHOSTTY_MODS_CTRL),
      (.option, GHOSTTY_MODS_ALT), (.command, GHOSTTY_MODS_SUPER), (.capsLock, GHOSTTY_MODS_CAPS),
    ] where e.modifierFlags.contains(flag) { v |= m.rawValue }
    return ghostty_input_mods_e(rawValue: v)
  }
  override func keyDown(with event: NSEvent) { key(event, false) }
  override func keyUp(with event: NSEvent) { key(event, true) }
  private func key(_ event: NSEvent, _ up: Bool) {
    guard !covered else { return }
    guard !Workspace.shared.finding else { return }
    wake()
    guard let surface else { return }
    var k = ghostty_input_key_s()
    k.action =
      up ? GHOSTTY_ACTION_RELEASE : event.isARepeat ? GHOSTTY_ACTION_REPEAT : GHOSTTY_ACTION_PRESS
    k.mods = mods(event)
    k.keycode = UInt32(event.keyCode)
    k.unshifted_codepoint =
      event.characters(byApplyingModifiers: [])?.unicodeScalars.first?.value ?? 0
    if !up && event.modifierFlags.intersection([.control, .command]).isEmpty {
      translating = true
      inserted = nil
      interpretKeyEvents([event])
      translating = false
      if hasMarkedText() { return }
      if let text = inserted, let c = text.unicodeScalars.first, c.value >= 32, c.value != 127,
        !(0xf700...0xf8ff).contains(c.value)
      {
        k.consumed_mods = ghostty_input_mods_e(rawValue: k.mods.rawValue & 5)
        text.withCString {
          k.text = $0
          _ = ghostty_surface_key(surface, k)
        }
        return
      }
    }
    _ = ghostty_surface_key(surface, k)
  }
  override func doCommand(by selector: Selector) {}
  func plain(_ x: Any) -> String { (x as? NSAttributedString)?.string ?? x as? String ?? "" }
  func insertText(_ string: Any, replacementRange: NSRange) {
    let s = plain(string)
    unmarkText()
    if translating {
      inserted = (inserted ?? "") + s
    } else if let surface {
      let input = s.replacingOccurrences(of: "\n", with: "\r")
      _ = ghostty_surface_commit_text(surface, input, UInt(input.utf8.count))
    }
  }
  func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
    marked = plain(string)
    if let surface { ghostty_surface_preedit(surface, marked, UInt(marked.utf8.count)) }
  }
  func unmarkText() {
    if !marked.isEmpty {
      marked = ""
      if let surface { ghostty_surface_preedit(surface, nil, 0) }
    }
  }
  func hasMarkedText() -> Bool { !marked.isEmpty }
  func markedRange() -> NSRange {
    NSRange(location: marked.isEmpty ? NSNotFound : 0, length: marked.utf16.count)
  }
  func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
  func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
  func attributedSubstring(forProposedRange: NSRange, actualRange: NSRangePointer?)
    -> NSAttributedString?
  { nil }
  func characterIndex(for: NSPoint) -> Int { NSNotFound }
  func firstRect(forCharacterRange: NSRange, actualRange: NSRangePointer?) -> NSRect {
    var x = 0.0
    var y = 0.0
    var w = 0.0
    var h = 0.0
    if let surface { ghostty_surface_ime_point(surface, &x, &y, &w, &h) }
    return window?.convertToScreen(
      convert(NSRect(x: x, y: bounds.height - y, width: w, height: h), to: nil)) ?? .zero
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach { removeTrackingArea($0) }
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .inVisibleRect, .activeInKeyWindow], owner: self,
        userInfo: nil))
  }
  override func mouseMoved(with e: NSEvent) {
    guard !covered else { return }
    wake()
    let p = convert(e.locationInWindow, from: nil)
    if let surface { ghostty_surface_mouse_pos(surface, p.x, bounds.height - p.y, mods(e)) }
  }
  override func mouseDown(with e: NSEvent) {
    guard !covered else { return }
    window?.makeFirstResponder(self)
    mouseMoved(with: e)
    if let surface {
      _ = ghostty_surface_mouse_button(surface, GHOSTTY_MOUSE_PRESS, GHOSTTY_MOUSE_LEFT, mods(e))
    }
  }
  override func mouseDragged(with e: NSEvent) { mouseMoved(with: e) }
  override func mouseUp(with e: NSEvent) {
    guard !covered else { return }
    mouseMoved(with: e)
    if let surface {
      _ = ghostty_surface_mouse_button(surface, GHOSTTY_MOUSE_RELEASE, GHOSTTY_MOUSE_LEFT, mods(e))
    }
    changed?()
  }
  override func scrollWheel(with e: NSEvent) {
    guard !covered else { return }
    mouseMoved(with: e)
    if let surface {
      ghostty_surface_mouse_scroll(
        surface, e.scrollingDeltaX, e.scrollingDeltaY, e.hasPreciseScrollingDeltas ? 1 : 0)
    }
  }
}

@_cdecl("telarmux_output_ready")
public func telarmuxOutputReady() { Terminal.signalOutput() }
