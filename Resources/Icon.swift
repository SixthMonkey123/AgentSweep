import AppKit

// PineJetty (青松坞) brand mark derived from TidyDock Lab's official 44×44 SVG mark:
// deep pine rounded tile (#154e42), double-tier pine tree (#c9edae), and warm ivory jetty (#f6f5ea).
func pt(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
  let scale: CGFloat = 904.0 / 44.0
  // SVG uses Y-down; AppKit draws Y-up.
  return NSPoint(x: 60.0 + x * scale, y: 60.0 + (44.0 - y) * scale)
}

func draw(_ small: Bool) {
  let tileRect = NSRect(x: 60, y: 60, width: 904, height: 904)
  let tile = NSBezierPath(roundedRect: tileRect, xRadius: 212, yRadius: 212)

  if small {
    NSColor(srgbRed: 0.082, green: 0.306, blue: 0.259, alpha: 1).setFill() // #154e42
    tile.fill()
  } else {
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    let bg = NSGradient(
      starting: NSColor(srgbRed: 0.102, green: 0.361, blue: 0.306, alpha: 1), // #1a5c4e top
      ending: NSColor(srgbRed: 0.067, green: 0.247, blue: 0.208, alpha: 1)    // #113f35 bottom
    )!
    bg.draw(in: tileRect, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    let rim = NSBezierPath(roundedRect: tileRect.insetBy(dx: 3, dy: 3), xRadius: 209, yRadius: 209)
    rim.lineWidth = 6
    NSColor(srgbRed: 0.788, green: 0.929, blue: 0.682, alpha: 0.16).setStroke()
    rim.stroke()
  }

  // Double-tier pine tree: M22 6 L12 19 H18 L8 30 H36 L26 19 H32 Z
  let tree = NSBezierPath()
  tree.move(to: pt(22, 6))
  tree.line(to: pt(12, 19))
  tree.line(to: pt(18, 19))
  tree.line(to: pt(8, 30))
  tree.line(to: pt(36, 30))
  tree.line(to: pt(26, 19))
  tree.line(to: pt(32, 19))
  tree.close()

  if small {
    NSColor(srgbRed: 0.788, green: 0.929, blue: 0.682, alpha: 1).setFill() // #c9edae
    tree.fill()
  } else {
    NSGraphicsContext.saveGraphicsState()
    tree.addClip()
    let leaf = NSGradient(
      starting: NSColor(srgbRed: 0.835, green: 0.953, blue: 0.745, alpha: 1), // #d5f3be top
      ending: NSColor(srgbRed: 0.729, green: 0.902, blue: 0.612, alpha: 1)    // #bae69c bottom
    )!
    leaf.draw(in: tree.bounds, angle: -90)
    NSGraphicsContext.restoreGraphicsState()
  }

  // Warm ivory trunk and jetty pier: M22 26 V35, M14 35 H30
  let pier = NSBezierPath()
  pier.move(to: pt(22, 26))
  pier.line(to: pt(22, 35))
  pier.move(to: pt(14, 35))
  pier.line(to: pt(30, 35))
  pier.lineCapStyle = .round
  pier.lineJoinStyle = .round
  pier.lineWidth = small ? 72 : 54
  NSColor(srgbRed: 0.965, green: 0.961, blue: 0.918, alpha: 1).setStroke() // #f6f5ea
  pier.stroke()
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
try ico.write(to: URL(fileURLWithPath: "PineJetty.ico"))
