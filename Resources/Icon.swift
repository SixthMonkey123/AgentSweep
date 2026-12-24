import AppKit

// Draw the mark at every required size. The tray uses a simplified silhouette.
func ink(_ rgb: Int, _ a: CGFloat = 1) -> NSColor {
  NSColor(
    srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
    blue: CGFloat(rgb & 255) / 255, alpha: a)
}
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
  NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}
func disk(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> NSBezierPath {
  NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}
func gradient(_ path: NSBezierPath, _ colors: [Int], _ angle: CGFloat = -90) {
  NSGradient(colors: colors.map { ink($0) })!.draw(in: path, angle: angle)
}
func stroke(_ p: NSBezierPath, _ color: NSColor, _ width: CGFloat) {
  p.lineWidth = width
  p.lineCapStyle = .round
  color.setStroke()
  p.stroke()
}
func layer(_ action: () -> Void) {
  NSGraphicsContext.saveGraphicsState()
  action()
  NSGraphicsContext.restoreGraphicsState()
}
func shadow(_ rgb: Int, _ opacity: CGFloat, _ y: CGFloat, _ blur: CGFloat, _ action: () -> Void) {
  layer {
    let s = NSShadow()
    s.shadowColor = ink(rgb, opacity)
    s.shadowOffset = NSSize(width: 0, height: y * scale)
    s.shadowBlurRadius = blur * scale
    s.set()
    action()
  }
}
func sparkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Int) {
  let p = NSBezierPath()
  p.move(to: NSPoint(x: 0, y: r))
  for _ in 0..<4 {
    p.curve(
      to: NSPoint(x: r, y: 0), controlPoint1: NSPoint(x: r * 0.19, y: r * 0.27),
      controlPoint2: NSPoint(x: r * 0.27, y: r * 0.19))
    var t = AffineTransform()
    t.rotate(byDegrees: 90)
    p.transform(using: t)
  }
  var t = AffineTransform()
  t.translate(x: x, y: y)
  p.transform(using: t)
  ink(color).setFill()
  p.fill()
}
var scale: CGFloat = 1
func draw(_ small: Bool) {
  let tile = box(64, 64, 896, 896, 212)
  shadow(0x031334, 0.35, -16, 22) {
    ink(0x171754).setFill()
    tile.fill()
  }
  gradient(tile, [0x7474ff, 0x4436cb, 0x241d71, 0x111536], -65)
  layer {
    tile.addClip()
    NSGradient(starting: ink(0x25efff, 0.72), ending: ink(0x008bff, 0))!.draw(
      fromCenter: NSPoint(x: 153, y: 800), radius: 1, toCenter: NSPoint(x: 153, y: 800),
      radius: 600, options: [])
    NSGradient(starting: ink(0x9e45ff, 0.87), ending: ink(0x4a32ff, 0))!.draw(
      fromCenter: NSPoint(x: 835, y: 160), radius: 1, toCenter: NSPoint(x: 835, y: 160),
      radius: 450, options: [])
    stroke(tile, ink(0xe8ffff, 0.33), 13)
  }
  layer {
    var t = AffineTransform()
    t.translate(x: 512, y: 502)
    t.rotate(byDegrees: -9)
    (t as NSAffineTransform).concat()
    let body = box(-288, -211, 576, 440, 178)
    shadow(0x090233, 0.65, -35, 40) {
      ink(0x354691).setFill()
      body.fill()
    }
    let stem = NSBezierPath()
    stem.move(to: .init(x: 12, y: 199))
    stem.line(to: .init(x: 12, y: 297))
    stroke(stem, ink(0xb4c6ff), 26)
    shadow(0x87fff7, 0.82, 0, 30) { gradient(disk(12, 302, 41), [0xffffff, 0x7fffff, 0x04c9f9]) }
    for x: CGFloat in [-324, 232] {
      let ear = box(x, -94, 92, 190, 46)
      gradient(ear, [0xb1ffff, 0x32e1fe, 0x2075ff])
      stroke(ear, ink(0x131f76, 0.42), 7)
    }
    gradient(body, [0xffffff, 0xe4f7ff, 0xaabaff, 0x6276df], -70)
    stroke(body, ink(0xebf9ff, 0.55), 7)
    let face = box(-247, -135, 494, 309, 139)
    stroke(face, ink(0x6a80c4), 14)
    gradient(face, [0x29396e, 0x0c123b, 0x171956])
    stroke(face, ink(0x040d39), 7)
    if !small {
      let glint = NSBezierPath()
      glint.move(to: .init(x: -214, y: 81))
      glint.curve(
        to: .init(x: 48, y: 145), controlPoint1: .init(x: -181, y: 158),
        controlPoint2: .init(x: -122, y: 150))
      stroke(glint, ink(0xb7efff, 0.26), 10)
    }
    for x: CGFloat in [-103, 103] {
      shadow(0x23eeff, 0.8, 0, 27) {
        gradient(box(x - 32, -23, 64, 113, 32), [0xffffff, 0x74fff9, 0x00d9ff])
      }
    }
    let smile = NSBezierPath()
    smile.move(to: .init(x: -37, y: -37))
    smile.curve(
      to: .init(x: 37, y: -37), controlPoint1: .init(x: -22, y: -71),
      controlPoint2: .init(x: 20, y: -71))
    stroke(smile, ink(0x89fff4), small ? 21 : 15)
  }
  // A luminous sweep around the visor.
  let swoosh = NSBezierPath()
  swoosh.move(to: .init(x: 204, y: 463))
  swoosh.curve(
    to: .init(x: 350, y: 211), controlPoint1: .init(x: 8, y: 250),
    controlPoint2: .init(x: 183, y: 180))
  swoosh.curve(
    to: .init(x: 869, y: 552), controlPoint1: .init(x: 568, y: 248),
    controlPoint2: .init(x: 785, y: 398))
  swoosh.curve(
    to: .init(x: 299, y: 291), controlPoint1: .init(x: 674, y: 368),
    controlPoint2: .init(x: 449, y: 287))
  swoosh.curve(
    to: .init(x: 204, y: 463), controlPoint1: .init(x: 171, y: 293),
    controlPoint2: .init(x: 146, y: 332))
  shadow(0x0b62ff, 0.6, -10, 20) { gradient(swoosh, [0x13ccff, 0x82fff1, 0xffffff], 22) }
  shadow(0xffb027, 0.5, 0, 25) { sparkle(804, 753, small ? 118 : 98, 0xffdd69) }
  if !small {
    sparkle(852, 838, 30, 0xfff9d2)
    sparkle(219, 738, 44, 0xcbfcff)
    sparkle(750, 219, 42, 0x8defff)
  }
}
let dir = URL(fileURLWithPath: "AppIcon.iconset")
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
  for multiplier in [1, 2] {
    let side = points * multiplier
    scale = CGFloat(side) / 1024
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
