import AppKit

let currentID = "org.agentsweep.desktop"
let legacyID = "org.agentsweep.legacy.AgentCacheAssistant"
let sweepIDs = [currentID, legacyID]

struct UpgradeError: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

// The marker lives in the same atomic write as the merged state. Never replace
// unreadable settings with defaults or migrate a previous opt-in to auto-clean.
func migrateAssistant(to state: URL) throws {
  let support = state.deletingLastPathComponent()
  let old = support.deletingLastPathComponent().appendingPathComponent(
    "AgentCacheAssistant/state.json")
  let current = fm.fileExists(atPath: state.path) ? try Data(contentsOf: state) : nil
  let decoder = JSONDecoder()
  var merged = try current.map { try decoder.decode(Prefs.self, from: $0) } ?? Prefs()
  guard merged.importedAssistant != true, fm.fileExists(atPath: old.path) else { return }
  let data = try Data(contentsOf: old)
  var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
  object["recentTrash"] = [String]()
  let prior = try decoder.decode(Prefs.self, from: JSONSerialization.data(withJSONObject: object))
  guard !prior.agents.isEmpty else { throw UpgradeError("Empty legacy settings") }
  let backup = support.appendingPathComponent("Backups/" + UUID().uuidString)
  try fm.createDirectory(
    at: backup, withIntermediateDirectories: true,
    attributes: [.posixPermissions: 0o700])
  try data.write(to: backup.appendingPathComponent("AgentCacheAssistant.json"), options: .atomic)
  try current?.write(to: backup.appendingPathComponent("AgentSweep.json"), options: .atomic)

  let baseline = Prefs()
  if merged.total == baseline.total { merged.total = prior.total }
  if merged.growth == baseline.growth { merged.growth = prior.growth }
  if merged.low == baseline.low { merged.low = prior.low }
  if merged.interval == baseline.interval { merged.interval = prior.interval }
  merged.discovery = merged.discovery && prior.discovery
  for var agent in prior.agents where !sweepIDs.contains(agent.id) {
    if let i = merged.agents.firstIndex(where: { $0.id == agent.id }) {
      if let original = defaults.first(where: { $0.id == agent.id }),
        merged.agents[i].limit == original.limit
      {
        merged.agents[i].limit = agent.limit
      }
      if agent.mode == 0 && merged.agents[i].mode == 1 { merged.agents[i].mode = 0 }
      for path in agent.extra where !merged.agents[i].extra.contains(path) {
        merged.agents[i].extra.append(path)
      }
    } else if !agent.builtIn && !merged.ignored.contains(agent.id) {
      agent.mode = 0
      merged.agents.append(agent)
    }
  }
  merged.agents.removeAll { sweepIDs.contains($0.id) }
  for id in sweepIDs { merged.history.removeValue(forKey: id) }
  for (id, samples) in prior.history where !sweepIDs.contains(id) {
    var seen = Set<Date>()
    merged.history[id] = ((merged.history[id] ?? []) + samples)
      .filter { seen.insert($0.date).inserted }.sorted { $0.date < $1.date }
  }
  merged.ignored = Array(Set(merged.ignored + prior.ignored)).sorted()
  merged.snooze.merge(prior.snooze, uniquingKeysWith: max)
  merged.log += prior.log.filter { !merged.log.contains($0) }
  merged.importedAssistant = true
  try JSONEncoder().encode(merged).write(to: state, options: .atomic)
  try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: state.path)
}

func otherCopies() -> [NSRunningApplication] {
  sweepIDs.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
    .filter { $0.processIdentifier != getpid() && !$0.isTerminated }
}

@discardableResult func lockState() throws -> Int32 {
  let support = storeURL.deletingLastPathComponent()
  try fm.createDirectory(at: support, withIntermediateDirectories: true)
  // Kept open until process exit. The OS releases the lock even on a crash.
  let fd = open(
    support.appendingPathComponent(".instance").path,
    O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
  guard fd >= 0, flock(fd, LOCK_EX | LOCK_NB) == 0 else {
    throw UpgradeError(
      L("已有实例在运行或无法锁定设置。", "Another instance is running or settings cannot be locked."))
  }
  return fd
}

func prepareLaunch() {
  let cli = CommandLine.arguments.contains("--install")
  do {
    let source = Bundle.main.bundleURL.standardizedFileURL
    let local = url(home + "/Applications/AgentSweep.app")
    let system = url("/Applications/AgentSweep.app")
    let target = fm.fileExists(atPath: system.path) ? system : local
    var redundant = [URL]()
    if target.path == system.path && fm.fileExists(atPath: local.path) { redundant.append(local) }
    // Finder's Keep Both can give the manually opened update a numeric suffix.
    if [system, local].contains(where: {
      $0.deletingLastPathComponent().path == source.deletingLastPathComponent().path
    }),
      source.lastPathComponent.range(of: #"^AgentSweep [0-9]+\.app$"#, options: .regularExpression)
        != nil
    {
      redundant.append(source)
    }
    let legacyInstalled = [home + "/Applications", "/Applications"].contains {
      fm.fileExists(atPath: $0 + "/Agent 缓存助手.app")
    }
    if source.path != target.path || legacyInstalled || !redundant.isEmpty {
      if !cli {
        _ = NSApplication.shared
        NSApp.activate(ignoringOtherApps: true)
        guard
          ask(
            L("安装或更新 AgentSweep？", "Install or update AgentSweep?"),
            target.path + "\n"
              + L(
                "将退出正在运行的版本，合并设置，旧的「Agent 缓存助手」会移至废纸篓。请先结束正在执行的任务。",
                "Quit running versions, merge settings and move the legacy Agent 缓存助手 to Trash. Finish active tasks first."
              ) + redundant.map { "\n" + L("移至废纸篓 · ", "Move to Trash · ") + $0.path }.joined(),
            [L("取消", "Cancel"), L("安装并打开", "Install & open")]) == 1
        else { exit(0) }
      }
      try install(source: source, target: target, redundant: redundant)
      exit(0)
    }
    if cli { exit(0) }
    if let other = otherCopies().first(where: { $0.bundleIdentifier == legacyID }) {
      other.activate(options: [.activateAllWindows])
      throw UpgradeError(
        L("请先退出 Agent 缓存助手，再从下载包安装升级。", "Quit the legacy assistant and install from the download."))
    }
    if let previous = otherCopies().first(where: { $0.isFinishedLaunching }) {
      previous.activate(options: [.activateAllWindows])
      exit(0)
    }
    try lockState()
    try migrateAssistant(to: storeURL)
  } catch {
    if cli {
      FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    } else {
      _ = NSApplication.shared
      ask("AgentSweep", error.localizedDescription)
    }
    exit(1)
  }
}
