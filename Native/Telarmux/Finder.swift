import AppKit
import GhosttyKit

/// Resolve the current directory only on demand. A click on the terminal
/// pins a split, whereas a tab or sidebar entry follows its active split.
struct FinderTarget {
  let tab: String
  private let pane: String?
  private let process: String?

  init(tab: String) {
    self.tab = tab
    pane = nil
    process = nil
  }

  init?(tab: String, column: Int, row: Int) {
    let format = "#{pane_id} #{pid}-#{pane_pid} #{pane_left} #{pane_top} #{pane_width} #{pane_height} #{window_zoomed_flag} #{pane_active}"
    guard let list = tm(["list-panes", "-t", "=" + tab + ":", "-F", format]) else { return nil }
    for line in list.split(separator: "\n") {
      let fields = line.split(separator: " ")
      guard fields.count == 8 else { continue }
      if fields[6] == "1" {
        guard fields[7] == "1" else { continue }
      } else {
        guard let x = Int(fields[2]), let y = Int(fields[3]),
          let width = Int(fields[4]), let height = Int(fields[5]),
          column >= x, column < x + width, row >= y, row < y + height
        else { continue }
      }
      self.tab = tab
      pane = String(fields[0])
      process = String(fields[1])
      return
    }
    return nil
  }

  func directory() -> String? {
    // A final slash protects trailing whitespace from the command's line ending.
    let format = "#{session_name}\t#{pane_id}\t#{pid}-#{pane_pid}\t#{pane_current_path}/"
    guard let value = tm(["display-message", "-p", "-t", pane ?? ("=" + tab + ":"), format])
    else { return nil }
    let parts = value.split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false)
    guard parts.count == 4, parts[0] == tab,
      pane == nil || (pane == String(parts[1]) && process == String(parts[2])),
      parts[3].hasPrefix("/"), parts[3].count > 1
    else { return nil }
    let path = String(parts[3].dropLast())
    var folder: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &folder), folder.boolValue
    else { return nil }
    return path
  }
}

extension Workspace {
  func openInFinder(_ target: FinderTarget) {
    guard layout.tabs.contains(where: { $0.id == target.tab }),
      let path = target.directory(),
      NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path)
    else {
      error = L("Folder unavailable")
      return
    }
  }
}

extension Terminal {
  override func menu(for event: NSEvent) -> NSMenu? {
    guard let surface else { return nil }
    var grid = ghostty_surface_grid_metrics_s()
    guard ghostty_surface_grid_metrics(surface, &grid), grid.cell_width > 0, grid.cell_height > 0
    else { return nil }
    let point = convert(event.locationInWindow, from: nil)
    let x = (point.x - grid.padding_left) / grid.cell_width
    let y = (bounds.height - point.y - grid.padding_top) / grid.cell_height
    guard let target = FinderTarget(tab: Workspace.shared.active,
      column: min(max(0, Int(x)), Int(grid.columns) - 1),
      row: min(max(0, Int(y)), Int(grid.rows) - 1)) else { return nil }
    let menu = NSMenu()
    let item = menu.addItem(withTitle: L("Open in Finder"), action: #selector(showDirectory(_:)),
      keyEquivalent: "")
    item.target = self
    item.representedObject = target
    item.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
    return menu
  }

  @objc private func showDirectory(_ sender: NSMenuItem) {
    if let target = sender.representedObject as? FinderTarget {
      Workspace.shared.openInFinder(target)
    }
  }
}
