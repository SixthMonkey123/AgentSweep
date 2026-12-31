import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

let storeURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Application Support/AgentSweep/state.json")
func dateLabel(_ d: Date) -> String {
  d.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
}
@discardableResult func ask(_ title: String, _ info: String, _ actions: [String] = [L("知道了", "OK")])
  -> Int
{
  let alert = NSAlert()
  alert.messageText = title
  alert.informativeText = info
  for action in actions { alert.addButton(withTitle: action) }
  if actions.count > 1 {
    let cancel = actions.firstIndex(of: L("取消", "Cancel")) ?? actions.count - 1
    alert.buttons[cancel].keyEquivalent = "\u{1b}"
  }
  return alert.runModal().rawValue - 1000
}
final class Model: ObservableObject {
  @Published var prefs = Prefs()
  @Published var data = [String: Report]()
  @Published var selection = shared
  @Published var free: Int64 = -1
  @Published var deepOpen = false
  @Published var deepReport: DeepReport?
  var deepDate = Date.distantPast
  @Published var busy = false
  @Published var editingMonitors = false
  @Published private(set) var cleaningID: String?
  @Published var last: Date?
  @Published var newApps = [Agent]()
  @Published var banner = ""
  @Published var login = false
  @Published var reviewID: String?
  @Published var settings = false
  @Published private(set) var plan: MonitorPlan?
  private var scheduled: [Agent] { plan?.project(prefs.agents) ?? [] }
  private func replan() {
    let next = MonitorPlan.request(prefs.agents)
    if plan == next { return }
    let prior = plan?.active ?? []
    plan = next
    let unchanged = Set((next?.active ?? []).filter { prior.contains($0) }.map(\.id))
    data = data.filter { unchanged.contains($0.key) }
    dirty = true
    if stream != nil { observe() }
  }
  func priority(_ id: String) {
    guard !busy, let i = prefs.agents.firstIndex(where: { $0.id == id }) else { return }
    let item = prefs.agents.remove(at: i)
    prefs.agents.insert(item, at: 0)
    replan()
    save()
    refresh()
  }
  var usage: String {
    guard let plan else { return L("监控组件不可用", "Monitor unavailable") }
    if plan.state == "expired" { return L("授权已过期", "License expired") }
    if plan.state == "invalid" { return L("请验证授权", "Check license") }
    return L("监控项 ", "Monitors ") + "\(plan.used) / " + (plan.limit.map(String.init) ?? "∞ · Pro")
  }
  func isPausedPath(_ path: String) -> Bool {
    scheduled.first { $0.id == selection }?.extra.contains(path) != true
  }
  func pauseLabel(_ id: String) -> String {
    guard let plan, !plan.paused.contains(id) else { return L("暂停 · ", "Paused · ") }
    return plan.partial.contains(id) ? L("部分暂停 · ", "Partial · ") : ""
  }
  private func admit(_ trial: Prefs) -> Bool {
    guard let next = MonitorPlan.request(trial.agents) else {
      ask(L("监控组件不可用", "Monitor unavailable"), L("请重新安装完整应用。", "Reinstall the complete app."))
      return false
    }
    if next.complete { return true }
    let choice = ask(usage,
      L("每个应用和每个自选目录各占一项。请先移除旧项，或使用有效付费授权解锁无限监控。",
        "Each app and each custom folder uses one slot. Remove monitors or activate a paid license for unlimited monitoring."),
      [L("管理监控", "Manage monitors"), L("升级 Pro", "Upgrade to Pro"), L("取消", "Cancel")])
    if choice == 0 { editingMonitors = true }
    if choice == 1 { Task { @MainActor in _ = PineRegistration.choose() } }
    return false
  }
  private var stream: FileActivityMonitor?
  private var watched = [String]()
  private var dirty = true
  private var running = Set<String>()
  private var timer: Timer?
  private var lastAutomatic = [String: Date]()
  private var appNotice = Set<String>()
  private var pending = Set<String>()
  var pauseAutomatic: () -> Bool = { false }
  var status: ((String) -> Void)?
  var total: Int64 { data.values.reduce(0) { $0 + $1.size } }
  var totalStale: Int64 { data.values.reduce(0) { $0 + $1.staleSize } }
  var active: Agent { prefs.agents.first { $0.id == selection } ?? defaults[0] }
  var current: Report { data[selection] ?? Report() }
  private let settingsURL: URL
  init(settingsURL: URL = storeURL) {
    self.settingsURL = settingsURL
    if let raw = try? Data(contentsOf: settingsURL),
      let p = try? JSONDecoder().decode(Prefs.self, from: raw)
    {
      prefs = p
      prefs.normalizeMonitors()
      selection = prefs.agents.first?.id ?? ""
    } else if settingsURL == storeURL && !fm.fileExists(atPath: settingsURL.path) {
      // Do not fill a new profile with apps that have never been installed.
      for a in defaults where !a.app.isEmpty && !isDir(a.app) && roots(a).isEmpty {
        prefs.stopMonitoring(a.id)
      }
    }
    if prefs.usageLog == nil {
      // Do not carry over the old modal's "Later" timers into an empty inbox.
      prefs.usageLog = []
      prefs.snooze = [:]
    }
    replan()
    login = SMAppService.mainApp.status == .enabled
  }
  func save() {
    do {
      try fm.createDirectory(
        at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(prefs).write(to: settingsURL, options: .atomic)
      try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: settingsURL.path)
    } catch { banner = L("设置未能保存 · ", "Could not save settings · ") + error.localizedDescription }
  }
  func log(_ msg: String) {
    prefs.log.insert(dateLabel(Date()) + "  " + msg, at: 0)
    prefs.log = Array(prefs.log.prefix(100))
    save()
  }
  func change(_ mutate: (inout Agent) -> Void) {
    if let i = prefs.agents.firstIndex(where: { $0.id == selection }) {
      mutate(&prefs.agents[i])
      replan()
      save()
      dirty = true
    }
  }
  func toggleLogin(_ enabled: Bool) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      login = SMAppService.mainApp.status == .enabled
      if SMAppService.mainApp.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      }
    } catch { ask(L("无法更改登录启动", "Cannot update login item"), error.localizedDescription) }
  }
  func start() {
    replan()
    NotificationCenter.default.addObserver(forName: .init(PineRegistration.key), object: nil, queue: .main) { [weak self] _ in
      self?.replan()
      self?.refresh()
    }
    running = Set(scheduled.filter(\.running).map(\.id))
    timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
      self?.tick()
    }
    let center = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didWakeNotification,
    ] {
      center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        self?.dirty = true
      }
    }
    refresh()
  }
  func tick() {
    replan()
    guard !busy, !deepOpen, reviewID == nil else { return }
    let since = Date().timeIntervalSince(last ?? .distantPast)
    if (dirty && since >= 45) || since >= Double(prefs.interval * 60) { refresh() }
  }
  func observe() {
    let slides = scheduled.contains { $0.id == shared }
    let observeTemp = slides && (!isDir(slideRoot) || !isDir(snapshotRoot))
    let paths = Set(
      data.values.flatMap { $0.rows.map { $0.root.path } } + [
        "/Applications", home + "/Applications",
      ] + (slides ? [slideRoot, snapshotRoot] : []) + (observeTemp ? [tempRoot] : [])
    ).filter { isDir($0) }.sorted()
    guard paths != watched else { return }
    stream?.stop()
    watched = paths
    stream = FileActivityMonitor(paths: paths) {
      [weak self] changes in
      if changes.contains(where: {
        !$0.hasPrefix(tempRoot + "/") || $0.hasPrefix(slideRoot) || $0.hasPrefix(snapshotRoot)
      }) {
        self?.dirty = true
      }
    }
    stream?.start()
  }
  func updateWorkspaces(_ dirs: [String]) {
    let cleaned = Array(Set(dirs.filter { !$0.isEmpty && $0 != "/" && $0 != home && isDir($0) })).sorted()
    guard cleaned != workspaceCWDs else { return }
    workspaceCWDs = cleaned
    dirty = true
    if !busy && reviewID == nil { refresh() }
  }
  func refresh() {
    guard !busy, !deepOpen, reviewID == nil else { return }
    replan()
    busy = true
    dirty = false
    let agents = scheduled
    let blocked = prefs.blockedIDs.union(prefs.agents.map(\.id))
    let discovery = prefs.discovery
    let staleDays = prefs.effectiveStaleDays
    let due = Date().timeIntervalSince(deepDate) >= 600
    DispatchQueue.global(qos: .utility).async {
      let result = scan(agents, staleDays: staleDays)
      let deep = due ? try? DeepReport.load() : nil
      let free = freeSpace()
      let found = discovery ? discover(blocked) : []
      DispatchQueue.main.async {
        if due {
          self.deepDate = Date()
          self.deepReport = deep
        }
        // A user can stop several monitors while this snapshot is being scanned.
        self.replan()
        let snapshot = Dictionary(uniqueKeysWithValues: agents.map { ($0.id, $0.extra) })
        let monitored = Set(self.scheduled.filter { snapshot[$0.id] == $0.extra }.map(\.id))
        self.data = result.filter { monitored.contains($0.key) }
        self.free = free
        self.newApps = found.filter {
          !self.prefs.blockedIDs.contains($0.id) && !self.prefs.agents.map(\.id).contains($0.id)
        }
        self.last = Date()
        self.busy = false
        self.observe()
        self.update()
      }
    }
  }
  private func storageScope(_ agent: Agent?) -> Bool? {
    guard let agent, !agent.builtIn, !agent.app.isEmpty, VideoEditor(bundleID: agent.id) == nil else { return nil }
    return true
  }
  func comparableHistory(_ id: String) -> [Sample] {
    let storage = storageScope(prefs.agents.first { $0.id == id })
    let scope = Sample.browserScope(id)
    return (prefs.history[id] ?? []).filter { $0.includesAppStorage == storage && $0.includesBrowserCaches == scope }
  }
  func delta(_ id: String, _ hours: Double) -> Int64 {
    let samples = comparableHistory(id)
    guard let start = samples.first(where: { Date().timeIntervalSince($0.date) <= hours * 3600 })
    else { return 0 }
    return (data[id]?.size ?? 0) - start.size
  }
  // Scans only append local messages. Only the user can open the log or select a card.
  func notice(_ key: String, _ text: String, _ id: String?, hours: Double = 4) {
    let now = Date()
    guard (prefs.snooze[key] ?? .distantPast) < now else { return }
    prefs.snooze[key] = now.addingTimeInterval(hours * 3600)
    var entries = prefs.usageLog ?? []
    entries.insert(UsageMessage(id: UUID(), date: now, text: text, agentID: id, key: key), at: 0)
    prefs.usageLog = Array(entries.prefix(100))
  }

  func markUsageRead() {
    guard let latest = prefs.usageLog?.first?.id, prefs.lastReadUsage != latest else { return }
    prefs.lastReadUsage = latest
    save()
  }

  func update() {
    let previousMessage = prefs.usageLog?.first?.id
    let now = Date()
    let live = Set(scheduled.filter(\.running).map(\.id))
    let exited = running.subtracting(live)
    running = live
    let largest = data.max { $0.value.size < $1.value.size }?.key
    status?(bytes(total))
    if free >= 0 && free < Int64(prefs.low) * GB {
      notice(
        "low",
        L(
          "磁盘仅余 \(bytes(free))，建议查看占用最大的目录。",
          "Only \(bytes(free)) free. Review the largest folders."), largest)
    }
    var automatic: [Agent] = []
    for a in scheduled {
      guard let report = data[a.id] else { continue }
      var points = prefs.history[a.id] ?? []
      let old = points.last?.size ?? 0
      let scope = Sample.browserScope(a.id)
      if points.isEmpty || points.last?.includesAppStorage != storageScope(a) || points.last?.includesBrowserCaches != scope
        || now.timeIntervalSince(points.last!.date) >= 300
        || abs(old - report.size) > 50_000_000
      {
        points.append(Sample(date: now, size: report.size, includesBrowserCaches: scope, includesAppStorage: storageScope(a)))
        prefs.history[a.id] = Array(
          points.filter { now.timeIntervalSince($0.date) < 7 * 86400 }.suffix(2200))
      }
      if !a.app.isEmpty && !isDir(a.app) && !live.contains(a.id) && report.size > 0 {
        notice(
          "missing" + a.id,
          L(
            "\(a.name) 已不在原安装位置，还有 \(bytes(report.size)) 的受监控数据。",
            "\(a.name) moved or was removed. Monitored data still uses \(bytes(report.size))."),
          a.id, hours: 168)
      }
      let daily = delta(a.id, 24)
      if daily >= 500_000_000 {
        notice("review24" + a.id,
          L("\(a.name) 近 24 小时增长 \(bytes(daily))，当前占用 \(bytes(report.size))。",
            "\(a.name) grew by \(bytes(daily)) in 24 hours and now uses \(bytes(report.size))."), a.id, hours: 24)
      }
      let growth = delta(a.id, 1)
      if growth >= Int64(prefs.growth) * GB {
        notice(
          "growth" + a.id,
          L(
            "\(a.name) 近一小时增加了 \(bytes(growth))，当前占用 \(bytes(report.size))。",
            "\(a.name) grew by \(bytes(growth)) in the last hour to \(bytes(report.size))."), a.id)
      }
      if report.size >= Int64(a.limit) * GB {
        notice(
          "limit" + a.id,
          L(
            "\(a.name) 已占用 \(bytes(report.size))，超过设定的 \(a.limit) GB。",
            "\(a.name) uses \(bytes(report.size)), above the \(a.limit) GB alert."), a.id)
      }
      if live.contains(a.id) {
        pending.remove(a.id)
        continue
      }
      if report.size == 0 {
        pending.remove(a.id)
        prefs.snooze["exit" + a.id] = nil
      }
      if exited.contains(a.id) { pending.insert(a.id) }
      if report.ready > 0 && a.mode == 1
        && (pending.contains(a.id)
          || (a.id == shared && (prefs.snooze["exit" + a.id] == nil || old != report.size)))
      {
        notice(
          "exit" + a.id,
          L(
            "\(a.name) 已退出，有 \(bytes(report.ready)) 可以检查。请确认工作已保存。",
            "\(a.name) exited. Review \(bytes(report.ready)) after saving your work."), a.id,
          hours: 12)
        if (prefs.snooze["exit" + a.id] ?? .distantPast) > now { pending.remove(a.id) }
      }
      if a.mode == 2 && a.builtIn && a.id != shared && report.ready > 0
        && now.timeIntervalSince(lastAutomatic[a.id] ?? .distantPast) > 3600
      {
        automatic.append(a)
      }
    }
    if total >= Int64(prefs.total) * GB {
      notice(
        "total",
        L(
          "监控目录共占用 \(bytes(total))，已超过总量提醒值。",
          "Monitored folders use \(bytes(total)), above the configured alert."), largest)
    }
    if totalStale >= Int64(prefs.effectiveStaleLimitGB) * GB {
      let topStale = data.max { $0.value.staleSize < $1.value.staleSize }
      let topName =
        prefs.agents.first { $0.id == topStale?.key }?.name ?? L("监控目录", "Monitored folders")
      notice(
        "stale",
        L(
          "发现 \(bytes(totalStale)) 超过 \(prefs.effectiveStaleDays) 天未打开的历史文件（主要来自 \(topName)），建议前往「磁盘管理 → 长期未用」查看清理。",
          "Found \(bytes(totalStale)) untouched for \(prefs.effectiveStaleDays)+ days (largest: \(topName)). Review under Disk Management → Stale."
        ), topStale?.key, hours: 24)
    }
    if let a = newApps.first(where: { !appNotice.contains($0.id) }) {
      notice(
        "new" + a.id,
        L(
          "发现 \(a.name) 等 \(newApps.count) 个应用。可在「发现新应用」中选择是否加入。",
          "Found \(newApps.count) apps including \(a.name). Review them under Discovered."
        ), nil, hours: 168)
      appNotice.formUnion(newApps.map(\.id))
    }
    save()
    if !editingMonitors, !pauseAutomatic(), let a = automatic.first,
      prefs.agents.contains(where: { $0.id == a.id && $0.mode == 2 }),
      prefs.usageLog?.first?.id == previousMessage, !settings, reviewID == nil, let items = data[a.id]?.items
    {
      lastAutomatic[a.id] = now
      perform(a, items, true, nil)
    }
  }

  func perform(
    _ a: Agent, _ items: [Item], _ auto: Bool, _ original: String?, permanent: Bool = false
  ) {
    guard !busy, !deepOpen, !items.isEmpty else { return }
    if a.running {
      banner = L("请先保存并退出相关应用", "Save and quit the relevant apps first.")
      return
    }
    cleaningID = a.id
    busy = true
    DispatchQueue.global(qos: .utility).async {
      let out = clean(a, items, automatic: auto, original: original, permanent: permanent)
      DispatchQueue.main.async {
        self.cleaningID = nil
        self.busy = false
        let action = permanent ? L("永久删除", "Permanently deleted") : L("移入废纸篓", "Moved to Trash")
        if !out.trashPaths.isEmpty {
          self.prefs.recentTrash = Array((out.trashPaths + self.prefs.recentTrash).prefix(200))
        }
        self.banner =
          L(
            "\(a.name) · \(action) \(out.count) 项，\(bytes(out.size))，跳过 \(out.skipped) 项。",
            "\(a.name) · \(action) · \(out.count) items, \(bytes(out.size)), skipped \(out.skipped)."
          ) + out.error
        self.log(self.banner)
        self.refresh()
      }
    }
  }
  func add(_ a: Agent) {
    var trial = prefs
    trial.monitor(a)
    guard admit(trial) else { return }
    prefs = trial
    replan()
    newApps.removeAll { $0.id == a.id }
    selection = a.id
    banner = L("已加入 \(a.name)", "Added \(a.name)")
    save()
    dirty = true
    refresh()
  }
  func choose(_ app: Bool) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = !app
    panel.canChooseFiles = app
    panel.treatsFilePackagesAsDirectories = false
    panel.directoryURL = app ? url("/Applications") : url(home)
    panel.prompt = app ? L("加入应用", "Add app") : L("监控此目录", "Watch folder")
    if app { panel.allowedContentTypes = [.applicationBundle] }
    guard panel.runModal() == .OK, let path = panel.url?.resolvingSymlinksInPath().path else {
      return
    }
    if app {
      if let a = application(path) {
        add(a)
      } else {
        ask(
          L("请选择有效的 .app 文件", "Choose a valid .app"),
          L("需要可识别的应用标识。", "An application identifier is required."))
      }
    } else {
      let existing = prefs.agents.flatMap { roots($0).map { $0.path.lowercased() } }
      let p = path.lowercased()
      guard path != home, path != "/", path != tempRoot, path != home + "/Library",
        path != home + "/Library/Caches",
        !existing.contains(where: { $0 == p || $0.hasPrefix(p + "/") || p.hasPrefix($0 + "/") })
      else {
        ask(
          L("请选择更具体的目录", "Choose a more specific folder"),
          L(
            "请避开系统根目录、用户主目录和已被监控的路径。", "Avoid system roots, your home folder and overlapping paths."
          ))
        return
      }
      if prefs.agents.isEmpty || active.id == shared {
        add(
          Agent(
            id: UUID().uuidString, name: url(path).lastPathComponent, mode: 0, extra: [path],
            builtIn: false))
      } else {
        var trial = prefs
        guard let index = trial.agents.firstIndex(where: { $0.id == selection }) else { return }
        trial.agents[index].extra.append(path)
        guard admit(trial) else { return }
        change { $0.extra.append(path) }
        refresh()
      }
    }
  }
  func removeMonitor(_ id: String) {
    guard !busy, let agent = prefs.agents.first(where: { $0.id == id }) else { return }
    guard ask(L("停止监控“\(agent.name)”？", "Stop monitoring “\(agent.name)”?"),
      L("只移出缓存监控列表，不会删除文件。可从 ＋ 菜单恢复监控。",
        "No files will be deleted. Restore monitoring from the + menu."),
      [L("取消", "Cancel"), L("停止监控", "Stop monitoring")]) == 1, !busy else { return }
    stopMonitor(id)
  }

  // Only changes the monitor list. Keep other cards usable during scans.
  func stopMonitor(_ id: String) {
    guard cleaningID != id, prefs.agents.contains(where: { $0.id == id }) else { return }
    prefs.stopMonitoring(id)
    replan()
    if selection == id { selection = prefs.agents.first?.id ?? "" }
    data[id] = nil
    running.remove(id)
    pending.remove(id)
    lastAutomatic[id] = nil
    banner = ""
    status?(bytes(total))
    observe()
    save()
    // Reconcile shared paths on the next scheduled refresh, never per click.
    dirty = true
  }
}
