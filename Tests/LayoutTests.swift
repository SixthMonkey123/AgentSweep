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
    window.title = "AgentSweep"
    window.isReleasedWhenClosed = false
    WorkspaceView(m: Model(), w: workspace).install(in: window)
    if CommandLine.arguments.contains("--window-actions") {
      window.center()
      window.makeKeyAndOrderFront(nil)
      func settle() { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.65)) }
      settle()
      let frame = window.frame
      window.performZoom(nil)
      settle()
      precondition(window.frame != frame, "Zoom")
      window.performZoom(nil)
      settle()
      precondition(window.frame == frame, "Unzoom")
      window.standardWindowButton(.miniaturizeButton)!.performClick(nil)
      settle()
      precondition(window.isMiniaturized, "Minimize")
      window.deminiaturize(nil)
      settle()
      precondition(!window.isMiniaturized && window.isVisible, "Restore")
      window.standardWindowButton(.closeButton)!.performClick(nil)
      settle()
      precondition(!window.isVisible, "Close")
      print("PASS AppKit zoom, unzoom, minimize, restore and close")
      return
    }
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
        for page in [0, 1, 2, 0, 2, 1, 2, 0] {
          workspace.page = page
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
          host.layoutSubtreeIfNeeded()
          precondition(
            window.frame == frame && host.bounds.size == size, "Window changed on page \(page)")
          if populated && page == 2 {
            precondition(workspace.rows.count == 24, "Disk Management rows lost after round-trip")
            precondition(host.bounds.height > 400, "Disk Management collapsed after round-trip")
          }
          let pickers = controls(host)
          guard let nav = pickers.first(where: { $0.segmentCount == 3 }) else {
            fatalError("Navigation control not found")
          }
          let rect = host.convert(nav.bounds, from: nav)
          precondition(nav.selectedSegment == page)
          let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
          let frames = buttons.map { type -> NSRect in
            let button = window.standardWindowButton(type)!
            precondition(button.isEnabled && !button.isHidden)
            return button.convert(button.bounds, to: nil)
          }
          precondition(abs(frames[0].minX - rect.minX) <= 1, "Insets: \(frames) vs \(rect)")
          precondition(frames[0].maxX < frames[1].minX && frames[1].maxX < frames[2].minX)
          precondition(
            frames.allSatisfy {
              $0.midY == frames[0].midY && $0.minY >= window.contentLayoutRect.maxY
            })
          precondition(nav.label(forSegment: 2) == L("磁盘管理", "Disk Management"))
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
