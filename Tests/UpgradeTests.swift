import Foundation

@main struct UpgradeTests {
  static func main() throws {
    let sandbox = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: sandbox) }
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
