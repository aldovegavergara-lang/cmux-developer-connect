import SwiftUI

extension Color {
  init(rgb: UInt32) {
    self.init(.sRGB, red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }
}

struct Theme: Identifiable, Sendable {
  let id: String
  let title: String
  let light: Bool
  let chrome, background, foreground, muted, highlight, selection: UInt32
  let ansi: [UInt32]

  var accent: Color { Color(rgb: highlight) }
  func hex(_ value: UInt32) -> String { String(format: "%06x", value) }

  var terminalColors: String {
    let colors = ansi.enumerated().map { "palette = \($0.offset)=#\(hex($0.element))" }
    return ([
      "background = #\(hex(background))", "foreground = #\(hex(foreground))",
      "cursor-color = #\(hex(highlight))", "cursor-text = #\(hex(background))",
      "selection-background = #\(hex(selection))", "selection-foreground = #\(hex(foreground))",
    ] + colors).joined(separator: "\n")
  }

  // The ANSI indices retain their conventional meanings. Leave the extended
  // xterm cube alone for tools that rely on the exact 256-color indices.
  static let graphite = Theme(
    id: "graphite", title: L("Graphite"), light: false,
    chrome: 0x16171b, background: 0x101113, foreground: 0xe1e3e8, muted: 0xacafb9,
    highlight: 0xff925f, selection: 0x553929,
    ansi: [
      0x17191c, 0xff797e, 0x8fd199, 0xeac37c, 0x80adff, 0xd7a5f6, 0x7dd8d6, 0xd6d8de,
      0x8a909d, 0xff9d9f, 0xb3e4a4, 0xffda97, 0xabcaff, 0xe6c0ff, 0x96e9ea, 0xfafafa,
    ])
  static let fjord = Theme(
    id: "fjord", title: L("Fjord"), light: false,
    chrome: 0x283241, background: 0x212a36, foreground: 0xe5eef6, muted: 0xb2c4d5,
    highlight: 0x88d5e6, selection: 0x36566b,
    ansi: [
      0x1b212a, 0xf28f98, 0xa5d2a2, 0xf1cc88, 0x8db7ef, 0xd1a3d9, 0x85cdda, 0xd8e3ed,
      0x91a4b8, 0xffaeb1, 0xbfe7b8, 0xffdf9f, 0xb0d3fa, 0xe5c2ed, 0x9ee6ef, 0xf1f6fc,
    ])
  static let mocha = Theme(
    id: "mocha", title: L("Mocha"), light: false,
    chrome: 0x282537, background: 0x201e2d, foreground: 0xe4def6, muted: 0xbdb4d4,
    highlight: 0xc8a5fa, selection: 0x514269,
    ansi: [
      0x191622, 0xf492ac, 0xa6dba0, 0xefd18f, 0x92b8ff, 0xe4a9f6, 0x8ad9d1, 0xd6cee9,
      0xa29ab6, 0xffaec3, 0xbbe9b7, 0xffe5ac, 0xb0ceff, 0xf4c4fc, 0xabe9e4, 0xf3efff,
    ])
  static let daylight = Theme(
    id: "daylight", title: L("Daylight"), light: true,
    chrome: 0xeff1f4, background: 0xfafafa, foreground: 0x24252a, muted: 0x565e6c,
    highlight: 0x1c5eab, selection: 0xc4dcf8,
    ansi: [
      0x20242c, 0xac263b, 0x216b3b, 0x875710, 0x195ba7, 0x863d9a, 0x126a74, 0xd5d9df,
      0x656d7b, 0xbe2949, 0x14713d, 0x935410, 0x315dc5, 0x994296, 0x096d83, 0xffffff,
    ])
  static let all = [graphite, fjord, mocha, daylight]
}
