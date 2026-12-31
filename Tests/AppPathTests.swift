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
    precondition(CommonApp.all.count >= 50 && CommonApp.lookup("COM.ELECTRON.LARK")?.name == "Lark")
    let browser = Agent(id: "com.google.Chrome", name: "Chrome", app: "/fixture/Chrome.app", builtIn: false)
    let profile = "Library/Application Support/Google/Chrome/Default/"
    try put(profile + "Cache/Cache_Data")
    try put(profile + "Local Storage")
    try put("Library/Caches/Google/Chrome/Default")
    try fm.linkItem(at: temp.appendingPathComponent(profile + "Cache/Cache_Data/fixture"),
                    to: temp.appendingPathComponent(profile + "Cache/Cache_Data/second"))
    try fm.createSymbolicLink(at: temp.appendingPathComponent(profile + "external"), withDestinationURL: temp.appendingPathComponent(base + "Projects"))
    let common = CommonApp.locations(for: browser, userHome: temp.path)
    precondition(common.count == 2 && common.allSatisfy { $0.kind == .watch && $0.appStorage })
    let dataRow = scanRoot(common.first { !$0.cacheTree }!)
    let cacheRow = scanRoot(common.first { $0.cacheTree }!)
    precondition(dataRow.count == 2 && dataRow.cacheSize > 0 && dataRow.cacheSize < dataRow.size)
    precondition(cacheRow.cacheSize == cacheRow.size && cacheRow.size > 0)
    precondition(Report(rows: [cacheRow, dataRow]).ready == 0 && dataRow.options.isEmpty)
    try put("Library/Application Support/LarkShell/Cache")
    let lark = Agent(id: "com.electron.lark", name: "Lark", app: "/fixture/Lark.app", builtIn: false)
    precondition(CommonApp.locations(for: lark, userHome: temp.path).count == 1)
    precondition(CommonApp.locations(for: old, userHome: temp.path).isEmpty)
    print("PASS catalog, alias, sandbox, cache breakdown, duplicate links, watch-only data")
    if CommandLine.arguments.contains("--local-common") {
      for name in ["Lark", "Google Chrome", "Obsidian", "QuarkCloudDrive"] {
        guard let app = application("/Applications/" + name + ".app") else { continue }
        let dirs = roots(app)
        precondition(dirs.contains { $0.appStorage })
        print(name, "detected roots", dirs.count)
        if name == "Obsidian" || name == "QuarkCloudDrive" {
          let live = Report(rows: dirs.map { scanRoot($0) })
          precondition(live.size > 0 && live.ready == 0 && live.items.isEmpty)
          print(name, "total", live.size, "cache", live.rows.map(\.cacheSize).reduce(0,+))
        }
      }
    }
    let selected = appDataRoots(old, userHome: temp.path)
    precondition(selected.count == 4 && selected.allSatisfy { $0.kind == .watch })
    let report = Report(rows: selected.map { scanRoot($0) })
    precondition(report.size > 0 && report.items.isEmpty && report.ready == 0)
    try put("Movies/CapCut/User Data/Cache")
    let capcut = Agent(id: "com.lemon.lvoverseas", name: "CapCut", app: "/fixture/CapCut.app", builtIn: false)
    precondition(appDataRoots(capcut, userHome: temp.path).count == 1)
    let third = Agent(id: "com.example.app", name: "Other", app: "/fixture/Other.app", builtIn: false)
    try put("Library/Containers/com.example.app/Data/Library/Caches")
    precondition(CommonApp.locations(for: third, userHome: temp.path).count == 1)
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
