import AppKit

// One continuous sweep and a single glint, with no lighting or gradients.
func draw(_ small: Bool) {
  NSColor(srgbRed: 0.29, green: 0.25, blue: 0.87, alpha: 1).setFill()
  NSBezierPath(
    roundedRect: NSRect(x: 60, y: 60, width: 904, height: 904), xRadius: 212, yRadius: 212
  ).fill()
  let mark = NSBezierPath()
  mark.move(to: .init(x: 538, y: 730))
  mark.line(to: .init(x: 449, y: 730))
  mark.curve(
    to: .init(x: 428, y: 516), controlPoint1: .init(x: 281, y: 730),
    controlPoint2: .init(x: 281, y: 537))
  mark.line(to: .init(x: 587, y: 491))
  mark.curve(
    to: .init(x: 562, y: 270), controlPoint1: .init(x: 748, y: 467),
    controlPoint2: .init(x: 723, y: 270))
  mark.line(to: .init(x: 307, y: 270))
  mark.lineCapStyle = .round
  mark.lineWidth = small ? 142 : 122
  NSColor.white.setStroke()
  mark.stroke()
  let star = NSBezierPath()
  star.move(to: .init(x: 0, y: 131))
  for i in 0..<4 {
    let rotate = AffineTransform(rotationByDegrees: -90 * CGFloat(i))
    star.curve(
      to: rotate.transform(NSPoint(x: 131, y: 0)),
      controlPoint1: rotate.transform(NSPoint(x: 24, y: 40)),
      controlPoint2: rotate.transform(NSPoint(x: 40, y: 24)))
  }
  star.close()
  star.transform(using: AffineTransform(translationByX: 734, byY: 689))
  NSColor(srgbRed: 0.38, green: 1, blue: 0.82, alpha: 1).setFill()
  star.fill()
}
func layer(_ action: () -> Void) {
  NSGraphicsContext.saveGraphicsState()
  action()
  NSGraphicsContext.restoreGraphicsState()
}
let dir = URL(fileURLWithPath: "AppIcon.iconset")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
  for multiplier in [1, 2] {
    let side = points * multiplier
    let scale = CGFloat(side) / 1024
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    layer {
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
      NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
      draw(side <= 32)
    }
    let name = "icon_\(points)x\(points)" + (multiplier == 2 ? "@2x" : "") + ".png"
    try rep.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(name))
  }
}

// ICO directories can embed the same lossless PNG renditions as the Mac icon.
var ico = Data()
func word(_ number: Int, _ length: Int = 2) {
  for i in 0..<length { ico.append(UInt8(truncatingIfNeeded: number >> (8 * i))) }
}
let sizes = [16, 32, 64, 128, 256]
word(0)
word(1)
word(sizes.count)
var payload = Data()
for side in sizes {
  let name = side == 64 ? "icon_32x32@2x" : "icon_\(side)x\(side)"
  let data = try Data(contentsOf: dir.appendingPathComponent(name + ".png"))
  word(side, 1)
  word(side, 1)
  word(0)
  word(1)
  word(32)
  word(data.count, 4)
  word(6 + 16 * sizes.count + payload.count, 4)
  payload.append(data)
}
ico.append(payload)
try ico.write(to: URL(fileURLWithPath: "AgentSweep.ico"))
