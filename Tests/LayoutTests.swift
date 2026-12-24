import AppKit
import SwiftUI

// Exercise the production host offscreen without starting scanning, hooks or timers.
@main struct LayoutTests {
  @MainActor static func main() {
    _ = NSApplication.shared
    let workspace = Workspace()
    let window = NSWindow(
      contentRect: NSRect(x: 50, y: 100, width: 1030, height: 680),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    WorkspaceView(m: Model(), w: workspace).install(in: window)
    let host = window.contentView!

    func controls(_ view: NSView) -> [NSSegmentedControl] {
      if let picker = view as? NSSegmentedControl { return [picker] }
      return view.subviews.flatMap(controls)
    }
    for size in [
      NSSize(width: 1030, height: 680), window.contentMinSize,
      NSSize(width: 1200, height: 850),
    ] {
      window.setContentSize(size)
      let frame = window.frame
      var reference: NSRect?
      for populated in [false, true] {
        workspace.tasks =
          populated
          ? (0..<24).map { i in
            RunInfo(
              key: "\(i)", source: "Codex", status: "running", cwd: "/example", time: 1, start: 1,
              outputs: [], turn: "a", evidence: "session")
          } : []
        workspace.rows =
          populated
          ? (0..<24).map {
            ResultFile(path: "/example/\($0)", detail: "1", size: 128, group: 0)
          } : []
        for page in [0, 1, 2, 1, 0] {
          workspace.page = page
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
          host.layoutSubtreeIfNeeded()
          precondition(
            window.frame == frame && host.bounds.size == size, "Window changed on page \(page)")
          let pickers = controls(host)
          guard let nav = pickers.first(where: { $0.segmentCount == 3 }) else {
            fatalError("Navigation control not found")
          }
          let rect = host.convert(nav.bounds, from: nav)
          precondition(nav.selectedSegment == page)
          precondition(host.bounds.contains(rect) && rect.minY > 0 && rect.maxY < 44)
          if let reference { precondition(rect == reference, "Navigation moved on page \(page)") }
          reference = rect
          for picker in pickers where picker !== nav {
            precondition(
              host.convert(picker.bounds, from: picker).minY > 44, "Page overlaps navigation")
          }
        }
      }
      print("PASS \(size) · 10 renders · navigation \(reference!)")
    }
  }
}
