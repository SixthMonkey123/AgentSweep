import Foundation

@main struct AppPathTests {
  static func main() throws {
    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString).resolvingSymlinksInPath()
    defer { try? fm.removeItem(at: temp) }
    func put(_ suffix: String) throws {
      let dir = temp.appendingPathComponent(suffix)
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      try Data(repeating: 8, count: 8192).write(to: dir.appendingPathComponent("fixture"))
    }
    let base = "Movies/JianyingPro/User Data/"
    for sub in ["Cache", "SupplysStore", "CEF/Cache", "Log", "Projects", "Config", "MMKV"] {
      try put(base + sub)
    }
    let old = Agent(id: "com.lemon.lvpro", name: "VideoFusion-macOS", app: "/fixture/VideoFusion-macOS.app", mode: 0, builtIn: false)
    var prefs = Prefs()
    prefs.agents.append(old)
    prefs.normalizeMonitors()
    precondition(prefs.agents.last?.name == VideoEditor.jianying.displayName)
    let selected = appDataRoots(old, userHome: temp.path)
    precondition(selected.count == 4 && selected.allSatisfy { $0.kind == .watch })
    let report = Report(rows: selected.map { scanRoot($0) })
    precondition(report.size > 0 && report.items.isEmpty && report.ready == 0)
    try put("Movies/CapCut/User Data/Cache")
    let capcut = Agent(id: "com.lemon.lvoverseas", name: "CapCut", app: "/fixture/CapCut.app", builtIn: false)
    precondition(appDataRoots(capcut, userHome: temp.path).count == 1)
    let third = Agent(id: "com.example.app", name: "Other", app: "/fixture/Other.app", builtIn: false)
    try put("Library/Containers/com.example.app/Data/Library/Caches")
    precondition(appDataRoots(third, userHome: temp.path).count == 1)
    try fm.createSymbolicLink(at: temp.appendingPathComponent(base + "Proxy"), withDestinationURL: temp.appendingPathComponent(base + "Projects"))
    precondition(appDataRoots(old, userHome: temp.path).count == 4)
    print("PASS location mapping, migration, watch-only cache isolation and symlink handling")
    if CommandLine.arguments.contains("--local-jianying") {
      guard let app = application("/Applications/VideoFusion-macOS.app") else { fatalError("Missing app") }
      let appReport = Report(rows: roots(app).map { scanRoot($0) })
      precondition(appReport.size > 0 && appReport.ready == 0 && appReport.items.isEmpty)
      for row in appReport.rows { print(row.root.title, row.size) }
      print("Actual local total", appReport.size)
    }
  }
}
