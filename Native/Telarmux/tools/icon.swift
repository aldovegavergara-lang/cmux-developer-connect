import AppKit

@main enum Icon {
  static func main() throws {
    let dest = URL(fileURLWithPath: CommandLine.arguments[1])
    for n in [16, 32, 128, 256, 512] {
      for scale in 1...2 {
        let size = n * scale
        let rep = NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
          samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
          bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let c = NSGraphicsContext.current!.cgContext
        c.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
        let tile = NSBezierPath(
          roundedRect: NSRect(x: 85, y: 85, width: 854, height: 854), xRadius: 198, yRadius: 198)
        NSGradient(
          starting: NSColor(white: 0.22, alpha: 1), ending: NSColor(white: 0.048, alpha: 1))!
          .draw(in: tile, angle: -79)
        NSColor(white: 0.6, alpha: 0.33).setStroke()
        tile.lineWidth = 8
        tile.stroke()
        func thread(_ color: NSColor, _ points: [(Int, Int)], _ width: CGFloat = 66) {
          let p = NSBezierPath()
          p.lineJoinStyle = .round
          p.lineCapStyle = .round
          p.lineWidth = width
          for (i, v) in points.enumerated() {
            let loc = NSPoint(x: v.0, y: v.1)
            if i == 0 { p.move(to: loc) } else { p.line(to: loc) }
          }
          color.setStroke()
          p.stroke()
        }
        let tangerine = NSColor(srgbRed: 1, green: 0.51, blue: 0.25, alpha: 1)
        thread(.white, [(278, 692), (466, 512), (278, 332)])
        thread(tangerine, [(494, 692), (682, 512), (494, 332), (758, 332)])
        try rep.representation(using: .png, properties: [:])!.write(
          to: dest.appendingPathComponent("icon_\(n)x\(n)" + (scale == 1 ? "" : "@2x") + ".png"))
      }
    }

  }
}
