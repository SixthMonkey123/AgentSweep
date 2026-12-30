import Foundation

@main struct UpgradeTests {
  static func checkStorageMessages() throws {
    UserDefaults.standard.register(defaults: [PineRegistration.key: "personal"])
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: dir) }
    let file = dir.appendingPathComponent("usage.json")
    let model = Model(settingsURL: file)
    let id = workspaceCacheID
    model.prefs.history[id] = [
      Sample(date: Date().addingTimeInterval(-600), size: 0)
    ]
    model.prefs.total = 5
    model.prefs.growth = 1
    model.data[id] = Report(rows: [
      Row(root: Root(path: "/sample", title: "Test", kind: .watch), size: 5_500_000_000)
    ])
    model.free = 1
    model.banner = "unchanged"
    model.update()
    let messages = model.prefs.usageLog!
    let expected: Set<String> = ["low", "review24" + id, "growth" + id, "limit" + id, "total"]
    precondition(Set(messages.map(\.key)) == expected)
    precondition(model.banner == "unchanged" && model.selection == shared && !model.busy)
    model.update()
    precondition(model.prefs.usageLog?.map(\.id) == messages.map(\.id))
    let reopened = Model(settingsURL: file)
    precondition(reopened.prefs.usageLog?.first?.id == messages.first?.id)
    precondition(reopened.prefs.lastReadUsage == nil)
    reopened.markUsageRead()
    let read = Model(settingsURL: file)
    precondition(read.prefs.lastReadUsage == messages.first?.id)
    read.notice("limit" + id, "duplicate", id)
    precondition(read.prefs.usageLog?.count == expected.count)
    for i in 0...104 { read.notice("test\(i)", "message \(i)", nil) }
    precondition(read.prefs.usageLog?.count == 100 && read.prefs.usageLog?.first?.key == "test104")
    precondition(read.prefs.lastReadUsage != read.prefs.usageLog?.first?.id)
    print("PASS silent concurrent storage alerts, cooldown, restart, read state and retention")
  }

  static func checkMonitoring() throws {
    func restart(_ settings: Prefs) throws -> Prefs {
      var restored = try JSONDecoder().decode(Prefs.self, from: JSONEncoder().encode(settings))
      restored.normalizeMonitors()
      return restored
    }
    var prefs = try restart(Prefs())
    let custom = Agent(id: "custom.monitor", name: "Folder", mode: 0, extra: ["/test"], builtIn: false)
    prefs.monitor(custom)
    prefs.stopMonitoring(shared)
    prefs = try restart(prefs)
    precondition(!prefs.agents.contains { $0.id == shared } && prefs.blockedIDs.contains(shared))
    precondition(prefs.agents.first?.id == workspaceCacheID)
    for agent in prefs.agents { prefs.stopMonitoring(agent.id) }
    prefs = try restart(prefs)
    precondition(prefs.agents.isEmpty && prefs.blockedIDs.contains(custom.id))
    for agent in prefs.stopped ?? [] { prefs.monitor(agent) }
    prefs.monitor(custom)
    prefs = try restart(prefs)
    precondition(prefs.agents.count == defaults.count + 1 && prefs.blockedIDs.isEmpty)
    precondition(prefs.agents.last?.extra == custom.extra)
    var old = defaults[2]
    old.mode = 2
    prefs.stopMonitoring(old.id)
    prefs.monitor(old)
    precondition(prefs.agents.last?.mode == 1)
    print("PASS stopping and restoring built-ins, custom monitors, empty list and restart")
  }

  static func main() throws {
    try checkMonitoring()
    try checkStorageMessages()
    let sandbox = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: sandbox) }
    // Do not wait for a refresh between taps. In-flight scans must not lock the list.
    let monitorFile = sandbox.appendingPathComponent("monitors.json")
    let monitors = Model(settingsURL: monitorFile)
    monitors.editingMonitors = true
    monitors.stopMonitor(defaults[2].id)
    precondition(!monitors.busy && monitors.selection == shared)
    monitors.busy = true
    monitors.stopMonitor(shared)
    monitors.stopMonitor(defaults[3].id)
    precondition(monitors.busy && monitors.editingMonitors && monitors.selection == workspaceCacheID)
    let reloaded = Model(settingsURL: monitorFile)
    precondition(reloaded.prefs.agents.count == defaults.count - 3)
    precondition(reloaded.prefs.blockedIDs == Set([shared, defaults[2].id, defaults[3].id]))
    print("PASS consecutive removals both idle and mid-scan, without Done or a rescan")
    let profile = sandbox.resolvingSymlinksInPath().appendingPathComponent("session")
    let partition = "Partitions/preview/"
    let watched = ["Cache", "GPUCache", partition + "Code Cache",
                   partition + "Service Worker/CacheStorage"]
    for relative in watched + ["Local Storage", partition + "IndexedDB", "NotPartitions/a/Cache",
                               partition + "Service Worker/Database"] {
      let dir = profile.appendingPathComponent(relative)
      try fm.createDirectory(at: dir, withIntermediateDirectories: true)
      try Data(repeating: 23, count: 16384).write(to: dir.appendingPathComponent("fixture"))
      try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 100)], ofItemAtPath: dir.appendingPathComponent("fixture").path)
      try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 100)], ofItemAtPath: dir.path)
    }
    try fm.createSymbolicLink(at: profile.appendingPathComponent("Partitions/alias"),
                              withDestinationURL: profile)
    try fm.createSymbolicLink(at: profile.appendingPathComponent("Code Cache"),
                              withDestinationURL: profile.appendingPathComponent("Local Storage"))
    let hard = profile.deletingLastPathComponent().appendingPathComponent("links")
    try fm.createDirectory(at: hard, withIntermediateDirectories: true)
    let a = hard.appendingPathComponent("a")
    let b = hard.appendingPathComponent("b")
    try Data(repeating: 7, count: 16384).write(to: a)
    try fm.linkItem(at: a, to: b)
    let ledger = ScanLinks()
    let firstLink = measureWithStale(a.path, .watch, staleCutoff: 0, links: ledger).mark!
    let secondLink = measureWithStale(b.path, .watch, staleCutoff: 0, links: ledger).mark!
    precondition(firstLink.count == 1 && secondLink.count == 0 && secondLink.size == 0)
    precondition(measure(hard.path, .cache)?.safe == false)
    precondition(measure(hard.path, .watch)?.size == firstLink.size)
    let base = profile.resolvingSymlinksInPath().path
    let found = browserCacheRoots(base)
    precondition(Set(found.map(\.path)) == Set(watched.map { base + "/" + $0 }))
    let rows = found.map { scanRoot($0) }
    let report = Report(rows: rows)
    precondition(report.ready == 0 && report.items.isEmpty && report.size > 0)
    precondition(rows.allSatisfy { $0.count == 1 && !$0.incomplete && $0.root.kind == .watch })
    let offline = found.first { $0.path.hasSuffix("/CacheStorage") }!
    precondition(DeletionAdvice.forRoot(offline).tier == .caution)
    let priorPoint = Sample(date: Date(), size: 1)
    let currentPoint = Sample(date: Date(), size: 1234, includesBrowserCaches: true)
    let model = Model()
    model.prefs.history[workIDs[0]] = [priorPoint, currentPoint]
    model.data[workIDs[0]] = report
    precondition(model.delta(workIDs[0], 1) == report.size - 1234)
    precondition(model.prefs.history[workIDs[0]]?.count == 2)
    print("PASS browser profile coverage, watch-only safety and history scope")
    let state = sandbox.appendingPathComponent("AgentSweep/state.json")
    let prior = sandbox.appendingPathComponent("AgentCacheAssistant/state.json")
    for path in [state, prior] {
      try fm.createDirectory(
        at: path.deletingLastPathComponent(), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
    }
    let encoder = JSONEncoder()
    let decoder = JSONDecoder()
    var old = Prefs()
    old.agents[1].limit = 29
    old.agents[2].mode = 2
    old.agents += [
      Agent(id: "monitor", name: "Test", builtIn: false),
      Agent(id: currentID, name: "Self", builtIn: false),
    ]
    old.history["monitor"] = [Sample(date: Date(timeIntervalSince1970: 100), size: 42)]
    var now = Prefs()
    now.history["monitor"] = old.history["monitor"]
    now.recentTrash = ["Example"]
    let initial = try encoder.encode(now)
    try initial.write(to: state)
    try Data("invalid".utf8).write(to: prior)
    do {
      try migrateAssistant(to: state)
      fatalError("accepted invalid settings")
    } catch {}
    let untouched = try Data(contentsOf: state)
    precondition(untouched == initial)
    var json = try JSONSerialization.jsonObject(with: encoder.encode(old)) as! [String: Any]
    json.removeValue(forKey: "recentTrash")
    try JSONSerialization.data(withJSONObject: json).write(to: prior)
    try migrateAssistant(to: state)
    let first = try Data(contentsOf: state)
    let result = try decoder.decode(Prefs.self, from: first)
    precondition(result.importedAssistant == true && result.recentTrash == ["Example"])
    precondition(result.agents[1].limit == 29 && result.agents[2].mode == 1)
    precondition(result.agents.last?.id == "monitor" && result.history["monitor"]?.count == 1)
    try migrateAssistant(to: state)
    let second = try Data(contentsOf: state)
    precondition(first == second)
    try swapIn(state, prior, replacing: true)
    let swapped = try Data(contentsOf: prior)
    precondition(swapped == first)
    try swapIn(state, prior, replacing: true)
    let restored = try Data(contentsOf: state)
    precondition(restored == first)
    print(
      "Passed: invalid data, settings, history, permissions, repeat migration, swap and rollback")
    if CommandLine.arguments.contains("--dry-run") {
      let oldFile = storeURL.deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("AgentCacheAssistant/state.json")
      try Data(contentsOf: oldFile).write(to: prior)
      try Data(contentsOf: storeURL).write(to: state)
      try migrateAssistant(to: state)
      let p = try decoder.decode(Prefs.self, from: Data(contentsOf: state))
      print("Dry run", p.agents.map(\.name), p.history.values.map(\.count).reduce(0, +), "samples")
    }
  }
}
