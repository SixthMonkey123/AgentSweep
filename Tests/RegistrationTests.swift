import Foundation

@main struct RegistrationTests {
  static func main() throws {
    let apps = (0..<14).map { Agent(id: "demo.\($0)", name: "App", builtIn: false) }
    var linked = apps[0]
    linked.extra = ["/a", "/b"]
    let folder = Agent(id: UUID().uuidString, name: "测试", extra: ["/示例"], builtIn: false)
    let mixed = [linked, folder] + apps.dropFirst()
    let full = MonitorPlan.request(mixed, token: "personal")!
    precondition(!full.complete && full.limit == 10 && full.used == 10)
    precondition(full.project(mixed).count == 8)
    precondition(MonitorPlan.request(Array(apps.prefix(10)), token: "personal")!.complete)
    precondition(MonitorPlan.request(Array(apps.prefix(11)), token: "personal")!.paused == ["demo.10"])
    let partial = Array(apps[1...8]) + [linked]
    let projected = MonitorPlan.request(partial, token: "personal")!.project(partial)
    precondition(projected.last?.extra == ["/a"] && linked.extra.count == 2)
    precondition(PineRegistration.verify("invalid") == .invalid)
    precondition(MonitorPlan.request(mixed, token: "invalid")!.active.isEmpty)
    UserDefaults.standard.register(defaults: [PineRegistration.key:"personal"])
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: dir) }
    let file = dir.appendingPathComponent("settings")
    var prefs = Prefs()
    prefs.agents += apps
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    try JSONEncoder().encode(prefs).write(to: file)
    let model = Model(settingsURL: file)
    precondition(model.plan?.used == 10 && model.prefs.agents.count == prefs.agents.count)
    model.editingMonitors = true
    model.busy = true
    let waiting = model.plan!.paused[0]
    for agent in defaults { model.stopMonitor(agent.id) }
    precondition(model.editingMonitors && model.plan!.active.contains { $0.id == waiting })
    for app in apps.prefix(5) { model.stopMonitor(app.id) }
    precondition(model.plan?.used == 9)
    model.add(folder)
    let reloaded = Model(settingsURL: file)
    precondition(reloaded.plan?.used == 10 && reloaded.plan?.complete == true)
    print("PASS packaged monitor runtime and usage")
  }
}
