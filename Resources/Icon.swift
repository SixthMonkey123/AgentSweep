import AppKit

let dir = URL(fileURLWithPath: "AppIcon.iconset")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let side = CGFloat(points * scale)
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
    let bg = NSBezierPath(
      roundedRect: NSRect(x: side * 0.06, y: side * 0.06, width: side * 0.88, height: side * 0.88),
      xRadius: side * 0.21, yRadius: side * 0.21)
    NSGradient(
      starting: NSColor(red: 0.01, green: 0.29, blue: 0.38, alpha: 1),
      ending: NSColor(red: 0.05, green: 0.78, blue: 0.65, alpha: 1))!.draw(in: bg, angle: 65)
    for i in 0...2 {
      let y = side * (0.215 + 0.20 * CGFloat(i))
      NSColor.white.withAlphaComponent(0.6 + CGFloat(i) * 0.2).setFill()
      NSBezierPath(
        roundedRect: NSRect(x: side * 0.22, y: y, width: side * 0.56, height: side * 0.155),
        xRadius: side * 0.06, yRadius: side * 0.06
      ).fill()
      NSColor.systemTeal.setFill()
      NSBezierPath(
        ovalIn: NSRect(
          x: side * 0.625, y: y + side * 0.042, width: side * 0.07, height: side * 0.07)
      ).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    let file = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(file))
  }
}
