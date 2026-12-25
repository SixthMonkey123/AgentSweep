import AppKit
import SwiftUI

// Render each provider choice offscreen. Never invoke external services or move files.
@main struct ReviewLayoutTests {
  @MainActor static func main() {
    _ = NSApplication.shared
    let rows = (1...6).map { i in
      ResultFile(
        path: "/synthetic/\(i)/sample copy.txt", detail: "test", size: 2048, group: (i + 1) / 2)
    }
    let group = CopyReview(rows: Array(rows.prefix(2)), enabled: ["Codex"], tasks: [])!
    let ranking = CopyReview.Search(rows: rows, enabled: ["Codex"], tasks: [])
    var heights = [CGFloat]()
    for choice in ["", "@codex", "agent:Codex"] {
      let search = CopySearchView(search: ranking, review: { _ in fatalError() }, reviewer: choice)
      let files = CopyReviewView(group: group, finish: { _, _ in fatalError() }, reviewer: choice)
      for (index, content) in [AnyView(search), AnyView(files)].enumerated() {
        let host = NSHostingView(rootView: content)
        let window = NSWindow(
          contentRect: NSRect(x: 0, y: 0, width: 780, height: 568),
          styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
        window.setContentSize(host.fittingSize)
        host.layoutSubtreeIfNeeded()
        precondition(host.bounds.height <= 635 && host.bounds.width <= 780)
        if index == 0 {
          heights.append(host.bounds.height)
        } else {
          precondition(host.bounds.size == NSSize(width: 780, height: 568))
        }
        print("PASS review \(choice) · \(host.bounds.size)")
      }
    }
    precondition(heights[1] > heights[0] + 80 && heights[2] > heights[0] + 80)
  }
}
