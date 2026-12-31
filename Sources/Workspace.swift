import AppKit
import SwiftUI

struct RunInfo: Decodable, Identifiable {
  let key, source, status, cwd: String
  let time, start: Int
  let outputs: [String]
  let turn, evidence: String
  var title: String? = nil
  var displayTitle: String {
    let t = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if !t.isEmpty { return t }
    return folder
  }
  var group: Int {
    switch status {
    case "waiting": return 1
    case "running", "checking": return 2
    case "unknown", "verify": return 3
    default: return 4
    }
  }
  var signal: String {
    switch evidence {
    case "session": return L("本地记录", "Local log")
    case "stale": return L("30 分钟无更新", "No updates for 30 min")
    case "": return L("旧版记录", "Legacy")
    default: return L("回调 · ", "Hook · ") + evidence
    }
  }
  var noticeID: String { "\(key)-\(turn)-\(start)-\(status)-\(time)" }
  var id: String { key }
  var name: String { source == "WorkBuddyAI" ? "WorkBuddy AI" : source }
  var label: String {
    switch status {
    case "ended": return L("本轮结束", "Turn ended")
    case "waiting": return L("需要你处理", "Needs you")
    case "verify": return L("授权结果未知", "Approval unconfirmed")
    case "checking": return L("权限检查中", "Checking")
    case "interrupted": return L("已中断", "Interrupted")
    case "failed": return L("执行失败", "Failed")
    case "running": return L("执行中", "Running")
    default: return L("状态未知", "Unknown")
    }
  }
  var color: Color {
    switch status {
    case "waiting": return .orange
    case "checking": return .blue
    case "failed", "interrupted": return .red
    case "running": return .blue
    case "ended": return sea
    default: return .secondary
    }
  }
  var folder: String { URL(fileURLWithPath: cwd).lastPathComponent }
}
enum FileCategory: String, CaseIterable {
  case all, doc, image, video, audio, archive, code, logCache, folder, other
  var label: String {
    switch self {
    case .all: return L("全部类别", "All types")
    case .doc: return L("文档", "Documents")
    case .image: return L("图片", "Images")
    case .video: return L("视频", "Videos")
    case .audio: return L("音频", "Audio")
    case .archive: return L("压缩与安装包", "Archives & Installers")
    case .code: return L("代码与数据", "Code & Data")
    case .logCache: return L("缓存与日志", "Cache & Logs")
    case .folder: return L("文件夹", "Folders")
    case .other: return L("其他", "Other")
    }
  }
}

enum FileFilter {
  static let commonExtensions = [
    "pdf", "pptx", "docx", "xlsx", "zip", "dmg", "mp4", "mov",
    "png", "jpg", "jpeg", "log", "jsonl", "tmp", "md", "json",
  ]

  static func normalizedExtension(for path: String) -> String {
    let ext = url(path).pathExtension.lowercased()
    return ext.isEmpty ? "<none>" : ext
  }

  static func category(for row: ResultFile) -> FileCategory {
    let ext = url(row.path).pathExtension.lowercased()
    if row.detail.contains("过程缓存目录") { return .logCache }
    if ["log", "tmp", "temp", "bak", "swp", "swo", "part", "crdownload"].contains(ext)
      || row.detail.contains("临时/日志")
    {
      return .logCache
    }
    if [
      "pdf", "doc", "docx", "ppt", "pptx", "xls", "xlsx", "key", "pages", "numbers",
      "md", "txt", "rtf", "csv", "epub",
    ].contains(ext) {
      return .doc
    }
    if [
      "jpg", "jpeg", "png", "webp", "gif", "heic", "heif", "bmp", "tiff", "tif", "svg", "psd",
    ].contains(ext) {
      return .image
    }
    if ["mp4", "mov", "mkv", "avi", "webm", "m4v", "flv", "wmv", "ts"].contains(ext) {
      return .video
    }
    if ["mp3", "m4a", "wav", "flac", "aac", "ogg", "opus", "wma"].contains(ext) {
      return .audio
    }
    if [
      "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "dmg", "pkg", "iso", "apk", "ipa",
    ].contains(ext) {
      return .archive
    }
    if [
      "swift", "rs", "py", "js", "ts", "tsx", "jsx", "json", "jsonl", "yaml", "yml", "toml",
      "xml", "html", "htm", "css", "sql", "sqlite", "db", "sh", "zsh", "c", "cpp", "h",
      "java", "go", "kt", "rb", "php",
    ].contains(ext) {
      return .code
    }
    if ext.isEmpty && (row.detail.contains("目录") || isDir(row.path)) {
      return .folder
    }
    return .other
  }

  static func effectiveTier(
    for row: ResultFile,
    aiVerdicts: [String: AIVerdict],
    dupGuides: [String: DuplicateGuidance]
  ) -> String? {
    if let ai = aiVerdicts[row.path] {
      switch ai.action {
      case .delete: return "safe"
      case .review: return "caution"
      case .keep: return "keep"
      }
    }
    if let t = row.tier, !t.isEmpty { return t }
    if let dg = dupGuides[row.path] { return dg.tier.rawValue }
    return nil
  }

  static func apply(
    rows: [ResultFile],
    onlySelected: Bool,
    selectedPaths: Set<String>,
    tierFilter: String,
    categoryFilter: String,
    extFilter: String,
    aiVerdicts: [String: AIVerdict],
    dupGuides: [String: DuplicateGuidance]
  ) -> [ResultFile] {
    rows.filter { row in
      if onlySelected && !selectedPaths.contains(row.path) { return false }
      if tierFilter != "all" {
        guard effectiveTier(for: row, aiVerdicts: aiVerdicts, dupGuides: dupGuides) == tierFilter
        else { return false }
      }
      if categoryFilter != "all" && category(for: row).rawValue != categoryFilter {
        return false
      }
      if !extFilter.isEmpty && normalizedExtension(for: row.path) != extFilter {
        return false
      }
      return true
    }
  }
}

struct ResultFile: Decodable, Identifiable {
  let path, detail: String
  let size: Int64
  let group: Int
  var tier: String? = nil
  var advice: String? = nil
  var id: String { path }
}
struct EngineReply: Decodable {
  var tasks: [RunInfo]?
  var enabled: [String]?
  var rows: [ResultFile]?
  var skipped, total: Int?
  var truncated: Bool?
  var agent_protected: Int?
  var error: String?
}
let agents = ["Codex", "WorkBuddy", "WorkBuddyAI", "Antigravity", "DeepSeek"]
final class Workspace: ObservableObject {
  @Published var page = 0
  @Published var filter = 0
  var badge: ((Int) -> Void)?
  var filtered: [RunInfo] { filter == 0 ? tasks : tasks.filter { $0.group == filter } }
  var groups: [String] {
    [
      L("全部", "All"), L("需要你处理", "Needs you"), L("执行中", "Active"), L("待核实", "Unconfirmed"),
      L("已结束", "Closed"),
    ]
  }
  @Published var tasks = [RunInfo]()
  @Published var enabled = [String]()
  @Published var problem = ""
  @Published var changing = false
  @Published var folders = [String]()
  @Published var query = ""
  @Published var rows = [ResultFile]()
  @Published var mode = 0
  @Published var info = ""
  @Published var scanning = false
  @Published var writer = ""
  @Published var cacheTierFilter = "all"
  @Published var onlySelected = false
  @Published var categoryFilter = "all"
  @Published var extFilter = ""
  @Published var staleDays = 45
  @Published var staleMinMB = 10
  @Published var selectedPaths = Set<String>()
  @Published var aiVerdicts = [String: AIVerdict]()
  var hasActiveFilters: Bool {
    onlySelected || cacheTierFilter != "all" || categoryFilter != "all" || !extFilter.isEmpty
  }
  func resetFilters() {
    onlySelected = false
    cacheTierFilter = "all"
    categoryFilter = "all"
    extFilter = ""
  }
  var scanRoots: [String] { folders.isEmpty ? [home] : folders }
  var scopeLabel: String {
    if folders.isEmpty { return L("默认全盘", "Full disk") }
    if folders.count == 1 { return url(folders[0]).lastPathComponent }
    return L("已选 \(folders.count) 项", "\(folders.count) locations")
  }
  static func mountedVolumes() -> [(name: String, path: String)] {
    let base = "/Volumes"
    return kids(base).compactMap { name in
      guard !name.hasPrefix(".") else { return nil }
      let p = base + "/" + name
      guard isDir(p) else { return nil }
      let resolved = url(p).resolvingSymlinksInPath().path
      if resolved == "/" { return nil }
      return (name: name, path: p)
    }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }
  struct ModeSnapshot {
    var folders: [String]
    var query: String
    var rows: [ResultFile]
    var info: String
    var aiVerdicts: [String: AIVerdict] = [:]
    var onlySelected: Bool = false
    var cacheTierFilter: String = "all"
    var categoryFilter: String = "all"
    var extFilter: String = ""
  }
  var modeCache = [Int: ModeSnapshot]()
  var onWorkspaceDirs: (([String]) -> Void)?
  var since = 0, until = 0
  var notify: ((String) -> Void)?
  var initialized = false
  var pollTimer: Timer?
  var job: Process?
  private var notices = Set<String>()
  var protect: Bool {
    !initialized || !problem.isEmpty
      || tasks.contains { !["ended", "failed", "interrupted"].contains($0.status) }
  }
  func start() {
    poll()
    pollTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
      if let self, !self.enabled.isEmpty || !self.problem.isEmpty { self.poll() }
    }
  }
  @discardableResult func call(_ args: [String], _ done: @escaping (EngineReply) -> Void) -> Process
  {
    let p = Process()
    p.executableURL = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent(
      "agentsweep-core")
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardInput = FileHandle.nullDevice
    do {
      try p.run()
      DispatchQueue.global(qos: .utility).async {
        let raw = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        let reply =
          (try? JSONDecoder().decode(EngineReply.self, from: raw))
          ?? EngineReply(error: L("操作已停止或组件不可用", "Operation stopped or helper unavailable"))
        DispatchQueue.main.async { done(reply) }
      }
    } catch { DispatchQueue.main.async { done(EngineReply(error: error.localizedDescription)) } }
    return p
  }
  func poll(_ args: [String] = ["board"]) {
    guard !changing else { return }
    changing = true
    call(args) { r in
      self.changing = false
      self.problem =
        r.error ?? ((r.skipped ?? 0) > 0 ? L("部分会话无法解析", "Some sessions unreadable") : "")
      guard let list = r.tasks else { return }
      self.enabled = r.enabled ?? []
      let fresh = list.filter { t in
        ["waiting", "verify", "ended", "failed", "interrupted"].contains(t.status)
          && !self.notices.contains(t.noticeID)
          && (0..<180).contains(Int(Date().timeIntervalSince1970) - t.time)
      }
      if self.initialized && args.first == "board", let t = fresh.first {
        let headline =
          "\(t.name) · \(t.label)" + (fresh.count > 1 ? "  +\(fresh.count - 1)" : "")
        let detail = String(t.displayTitle.prefix(40))
        self.notify?(detail.isEmpty ? headline : "\(headline)\n\(detail)")
      }
      self.notices = Set(list.map(\.noticeID))
      self.tasks = list
      self.badge?(list.filter { $0.group == 1 }.count)
      self.initialized = true
      let cwds = Array(Set(list.map(\.cwd).filter { !$0.isEmpty })).sorted()
      self.onWorkspaceDirs?(cwds)
    }
  }
  func toggle(_ agent: String) {
    let on = enabled.contains(agent)
    let explain =
      agent == "DeepSeek"
      ? L("只读检查最近一天的本地会话日志，提取任务状态。", "Read recent local session logs for status only.")
      : L(
        "合并当前用户的任务回调，保留已有命令。请在客户端审核并重启会话。移动或卸载前请先关闭。",
        "Merge user hooks, keeping existing commands. Review hooks and restart sessions. Disconnect before moving or removing the app."
      )
    if on
      || ask(
        agent,
        explain
          + (agent == "Codex"
            ? L("同时从近期本地会话核对轮次起止。", "Also check recent local sessions for turn boundaries.") : "")
          + "\n"
          + L(
            "本地记录状态、时间、工作目录、文件写入路径和会话摘要 ID，不保存对话。",
            "Stores status, time, folder, write paths and hashed ID locally. No chat text."),
        [L("启用", "Enable"), L("取消", "Cancel")]) == 0
    {
      poll([on ? "disable" : "enable", agent])
    }
  }
  func related(_ t: RunInfo) {
    guard !scanning,
      ask(
        L("查看同期变化", "Show changes"),
        t.cwd + "\n"
          + L(
            "将检索此目录及子目录的修改时间，结果可能包含其他任务的文件。",
            "Check modification times recursively. Other tasks may also have changed files."),
        [L("查找", "Search"), L("取消", "Cancel")]) == 0
    else { return }
    folders = [t.cwd]
    mode = 5
    since = t.start
    until =
      ["ended", "failed", "interrupted"].contains(t.status)
      ? t.time + 2 : Int(Date().timeIntervalSince1970)
    query = ""
    page = 2
    search()
  }
  func saveCurrentMode() {
    modeCache[mode] = ModeSnapshot(
      folders: folders, query: query, rows: rows, info: info, aiVerdicts: aiVerdicts,
      onlySelected: onlySelected, cacheTierFilter: cacheTierFilter,
      categoryFilter: categoryFilter, extFilter: extFilter)
  }
  func switchMode(_ newMode: Int) {
    guard newMode != mode else { return }
    modeCache[mode] = ModeSnapshot(
      folders: folders, query: query, rows: rows, info: info, aiVerdicts: aiVerdicts,
      onlySelected: onlySelected, cacheTierFilter: cacheTierFilter,
      categoryFilter: categoryFilter, extFilter: extFilter)
    selectedPaths.removeAll()
    mode = newMode
    if let snap = modeCache[newMode], snap.folders == folders && snap.query == query {
      rows = snap.rows
      info = snap.info
      aiVerdicts = snap.aiVerdicts
      onlySelected = snap.onlySelected
      cacheTierFilter = snap.cacheTierFilter
      categoryFilter = snap.categoryFilter
      extFilter = snap.extFilter
    } else {
      rows = []
      info = ""
      aiVerdicts = [:]
      resetFilters()
    }
  }
  func openStaleSearch(days: Int) {
    staleDays = days
    folders = []
    query = ""
    resetFilters()
    selectedPaths.removeAll()
    mode = 8
    page = 2
    search()
  }
  func search() {
    guard !scanning else { return }
    let activeMode = mode
    let activeFolders = folders
    let rootsToScan = scanRoots
    let activeQuery = query
    let activeStaleDays = staleDays
    let arg4 = activeMode == 8 ? String(staleDays) : String(since)
    let arg5 = activeMode == 8 ? String(staleMinMB) : String(until)
    let scopeDesc = activeFolders.isEmpty
      ? L("默认全盘（用户目录）", "Full disk (Home)")
      : (activeFolders.count == 1
        ? url(activeFolders[0]).lastPathComponent
        : L("已选 \(activeFolders.count) 项", "\(activeFolders.count) locations"))
    scanning = true
    rows = []
    selectedPaths.removeAll()
    aiVerdicts = [:]
    resetFilters()
    info = L("正在扫描 \(scopeDesc)…", "Scanning \(scopeDesc)…")
    job = call(["scan", String(activeMode), activeQuery, arg4, arg5] + rootsToScan) { r in
      if activeMode == 8, let rawRows = r.rows, !rawRows.isEmpty {
        let cutoff = Date().timeIntervalSince1970 - Double(max(1, activeStaleDays)) * 86_400
        DispatchQueue.global(qos: .utility).async {
          var filtered = [ResultFile]()
          var spotProtected = 0
          for row in rawRows {
            if spotlightLastUsed(row.path) >= cutoff {
              spotProtected += 1
            } else {
              filtered.append(row)
            }
          }
          DispatchQueue.main.async {
            self.finishSearch(
              activeMode: activeMode, activeFolders: activeFolders, activeQuery: activeQuery,
              scopeDesc: scopeDesc, reply: r, rows: filtered, spotlightProtected: spotProtected)
          }
        }
      } else {
        self.finishSearch(
          activeMode: activeMode, activeFolders: activeFolders, activeQuery: activeQuery,
          scopeDesc: scopeDesc, reply: r, rows: r.rows ?? [], spotlightProtected: 0)
      }
    }
  }
  private func finishSearch(
    activeMode: Int, activeFolders: [String], activeQuery: String,
    scopeDesc: String, reply r: EngineReply, rows filtered: [ResultFile], spotlightProtected: Int
  ) {
    self.job = nil
    self.scanning = false
    self.rows = filtered
    let count = r.total ?? 0
    let skipped = r.skipped ?? 0
    let protectedTotal = (r.agent_protected ?? 0) + spotlightProtected
    if let err = r.error {
      self.info = err
    } else {
      var msg = L(
        "范围：\(scopeDesc) · 匹配 \(count) 项 · 显示 \(self.rows.count) 项 · 跳过 \(skipped) 项",
        "Scope: \(scopeDesc) · \(count) matches · \(self.rows.count) shown · \(skipped) skipped")
      if activeMode == 8 && protectedTotal > 0 {
        msg += L(
          " · 已保护近期本地/Agent打开文件 \(protectedTotal) 项",
          " · Protected \(protectedTotal) recently opened")
      }
      if r.truncated == true {
        msg += L(" · 已达扫描上限，可指定目录缩小范围", " · Hit scan limit, narrow scope for more")
      }
      self.info = msg
    }
    self.modeCache[activeMode] = ModeSnapshot(
      folders: activeFolders, query: activeQuery, rows: self.rows, info: self.info,
      aiVerdicts: self.aiVerdicts)
  }
}
struct WorkspaceView: View {
  @ObservedObject var m: Model
  @ObservedObject var w: Workspace
  @State private var showFleet = true
  var inset: CGFloat = 12
  func install(in window: NSWindow) {
    // Let AppKit lay out the traffic lights, including zoom and full-screen transitions.
    window.toolbarStyle = .unifiedCompact
    window.toolbar = NSToolbar(identifier: "AgentSweep.main")
    window.layoutIfNeeded()
    var content = self
    if let close = window.standardWindowButton(.closeButton) {
      content.inset = close.convert(close.bounds, to: nil).minX
    }
    let host = NSHostingView(rootView: content)
    // Keep the window constraints independent of the selected page's ideal size.
    host.sizingOptions = []
    window.contentView = host
    window.contentMinSize = NSSize(width: 925, height: 672)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Picker("", selection: $w.page) {
          Text(L("缓存监控", "Storage")).tag(0)
          Text(L("任务看板", "Tasks")).tag(1)
          Text(L("磁盘管理", "Disk Management")).tag(2)
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
        Spacer(minLength: 8)
        if w.scanning { ProgressView().controlSize(.small) }
        Button {
          w.page = 1
        } label: {
          Label(
            L("\(w.tasks.count) 个会话", "\(w.tasks.count) sessions"), systemImage: "rectangle.stack")
        }.buttonStyle(.plain)
        Divider().frame(height: 16)
        HStack(spacing: 5) {
          PineMark(size: 18)
          Text(L("青松坞", "PineJetty"))
            .font(.system(size: 12.5, weight: .bold))
            .lineLimit(1)
        }
        .fixedSize()
        UsageLogButton(model: m) { id in
          if let id { m.selection = id }
          w.page = 0
        }
      }
      .padding(.horizontal, inset)
      .frame(height: 44)
      Divider()
      // Empty states and long lists share the same viewport below the navigation.
      pageContent
        .frame(
          minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity,
          alignment: .topLeading
        )
        .clipped()
    }.tint(sea)
  }

  // 保持三个页面常驻挂载，避免切回「磁盘管理」时视图重建或 ScrollView 塌陷空白。
  private var pageContent: some View {
    ZStack(alignment: .topLeading) {
      Dashboard(m: m, onOpenStale: { days in w.openStaleSearch(days: days) })
        .frame(
          minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity,
          alignment: .topLeading
        )
        .opacity(w.page == 0 ? 1 : 0)
        .allowsHitTesting(w.page == 0)
        .accessibilityHidden(w.page != 0)
        .zIndex(w.page == 0 ? 1 : 0)
      taskView
        .frame(
          minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity,
          alignment: .topLeading
        )
        .opacity(w.page == 1 ? 1 : 0)
        .allowsHitTesting(w.page == 1)
        .accessibilityHidden(w.page != 1)
        .zIndex(w.page == 1 ? 1 : 0)
      FilesView(w: w)
        .frame(
          minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity,
          alignment: .topLeading
        )
        .opacity(w.page == 2 ? 1 : 0)
        .allowsHitTesting(w.page == 2)
        .accessibilityHidden(w.page != 2)
        .zIndex(w.page == 2 ? 1 : 0)
    }
  }

  var taskView: some View {
    let filterColors: [Color] = [sea, .orange, .blue, .yellow, sea]
    let filterIcons = ["square.grid.2x2.fill", "hand.raised.fill", "bolt.fill", "questionmark.circle.fill", "checkmark.circle.fill"]
    return VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 10) {
        Text(L("任务看板", "Task activity")).font(.title3.bold())
        let needsYou = w.tasks.filter { $0.group == 1 }.count
        if needsYou > 0 {
          Badge(text: L("\(needsYou) 项待处理", "\(needsYou) need you"), color: .orange)
        }
        Spacer()
        if w.protect {
          Label(L("任务运行中 · 已暂停自动清理", "Auto-clean paused"), systemImage: "shield.lefthalf.filled")
            .font(.caption).foregroundStyle(.orange)
            .padding(.horizontal, 9).padding(.vertical, 3.5)
            .background(.orange.opacity(0.11), in: Capsule())
        }
        Button {
          showFleet.toggle()
        } label: {
          Label(
            showFleet ? L("收起接入", "Hide agents") : L("接入管理", "Agents"),
            systemImage: showFleet ? "chevron.up" : "chevron.down")
        }.controlSize(.small)
        Button {
          w.poll()
        } label: {
          Label(L("刷新", "Refresh"), systemImage: "arrow.clockwise")
        }.disabled(w.changing).controlSize(.small)
      }

      // 紧凑单行 Agent 舰队接入条（可一键收起释放更多列表高度）
      if showFleet {
        HStack(spacing: 7) {
          ForEach(agents, id: \.self) { a in
            let connected = w.enabled.contains(a)
            let activeCount = w.tasks.filter { $0.source == a && $0.group <= 2 }.count
            let displayName = a == "WorkBuddyAI" ? "WorkBuddy AI" : a
            Button {
              w.toggle(a)
            } label: {
              HStack(spacing: 7) {
                AgentAvatar(
                  source: a, size: 22,
                  badgeColor: connected ? (activeCount > 0 ? .blue : sea) : .secondary.opacity(0.45))
                Text(displayName).font(.caption.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 0)
                if connected {
                  Text(activeCount > 0 ? "\(activeCount)" : "✓")
                    .font(.system(size: 10, weight: .bold)).monospacedDigit()
                    .foregroundStyle(activeCount > 0 ? .blue : sea)
                }
              }
              .padding(.horizontal, 8).padding(.vertical, 5)
              .frame(minWidth: 0, maxWidth: .infinity)
              .background(
                connected ? sea.opacity(0.09) : Color.secondary.opacity(0.055),
                in: RoundedRectangle(cornerRadius: 9))
              .overlay(
                RoundedRectangle(cornerRadius: 9)
                  .strokeBorder(
                    connected ? sea.opacity(0.40) : Color.secondary.opacity(0.16),
                    lineWidth: connected ? 1.2 : 1))
            }
            .buttonStyle(.plain)
            .disabled(w.changing)
            .help(
              connected
                ? L("\(displayName) 已接入（点击断开）", "\(displayName) connected (click to disconnect)")
                : L("点击接入 \(displayName)", "Connect \(displayName)"))
          }
        }
      }

      if !w.problem.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
          Text(w.problem).font(.callout).foregroundStyle(.orange)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
      }

      // 彩色胶囊状态筛选栏
      HStack(spacing: 6) {
        ForEach(w.groups.indices, id: \.self) { idx in
          let count = idx == 0 ? w.tasks.count : w.tasks.filter { $0.group == idx }.count
          let active = w.filter == idx
          let tint = filterColors[idx]
          Button {
            w.filter = idx
          } label: {
            HStack(spacing: 4) {
              Image(systemName: filterIcons[idx]).font(.system(size: 10, weight: .semibold))
              Text(w.groups[idx]).font(.caption.weight(active ? .semibold : .medium))
              Text("\(count)")
                .font(.system(size: 10, weight: .bold))
                .monospacedDigit()
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(active ? Color.white.opacity(0.24) : tint.opacity(0.15), in: Capsule())
            }
            .foregroundStyle(active ? .white : (idx == 3 ? .primary : tint))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(active ? tint : tint.opacity(0.10), in: Capsule())
          }.buttonStyle(.plain)
        }
        Spacer()
      }

      if w.tasks.isEmpty {
        VStack(spacing: 18) {
          ZStack {
            Circle().fill(sea.opacity(0.10)).frame(width: 72, height: 72)
            Image(systemName: "rectangle.stack.badge.person.crop")
              .font(.system(size: 30, weight: .medium)).foregroundStyle(sea)
          }
          VStack(spacing: 4) {
            Text(L("等待新的 Agent 会话", "Waiting for Agent sessions"))
              .font(.title3.bold())
            Text(L("接入上方任意 Agent 后，在原应用开启新任务即可实时同步状态", "Connect an Agent above, then start a session to track live progress."))
              .font(.callout).foregroundStyle(.secondary)
          }
          HStack(spacing: 10) {
            taskGuideStep("1", "cursorarrow.click.2", .blue, L("点击接入 Agent", "Connect Agent"), L("合并本地 Hook 回调", "Adds safe local hooks"))
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            taskGuideStep("2", "play.circle.fill", .orange, L("开启新会话", "Start a session"), L("在原应用正常干活", "Work normally in the app"))
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            taskGuideStep("3", "bell.badge.fill", sea, L("实时提醒与归档", "Live alerts"), L("桌面浮窗即时提醒", "Instant desktop alerts"))
          }
          .frame(maxWidth: 680)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if w.filtered.isEmpty {
        ContentUnavailableView(L("这个分类暂无任务", "No tasks here"), systemImage: "checkmark.circle")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          taskRows
        }
      }
    }.padding(20)
  }

  private var taskRows: some View {
    LazyVStack(spacing: 6) {
      ForEach(w.filtered) { t in
        HStack(spacing: 0) {
          RoundedRectangle(cornerRadius: 2)
            .fill(t.color)
            .frame(width: 4)
            .padding(.vertical, 6)
            .padding(.leading, 5)
          HStack(spacing: 10) {
            AgentAvatar(source: t.source, size: 30, badgeColor: t.color)
            VStack(alignment: .leading, spacing: 2) {
              HStack(spacing: 6) {
                Text(t.name + " · " + (t.displayTitle.isEmpty ? String(t.key.prefix(7)) : t.displayTitle))
                  .font(.system(size: 13.5, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                Badge(text: t.label, color: t.color)
              }
              HStack(spacing: 8) {
                Label(t.signal, systemImage: "dot.radiowaves.left.and.right")
                  .font(.caption2).foregroundStyle(.secondary)
                Text(dateLabel(Date(timeIntervalSince1970: Double(t.time))))
                  .font(.caption2).foregroundStyle(.secondary)
                if !t.cwd.isEmpty {
                  Text((t.cwd as NSString).abbreviatingWithTildeInPath)
                    .font(.caption2).foregroundStyle(.tertiary)
                    .lineLimit(1).truncationMode(.middle).help(t.cwd)
                }
              }
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
              if !t.outputs.isEmpty {
                Menu {
                  ForEach(t.outputs, id: \.self) { file in
                    Button(file) { FinderActions.open(file, fileAllowed: true) }
                  }
                } label: {
                  Label(L("写入(\(t.outputs.count))", "Writes(\(t.outputs.count))"), systemImage: "doc.badge.gearshape")
                }.controlSize(.small).fixedSize()
              }
              if !t.cwd.isEmpty {
                Button(L("同期文件", "Related")) { w.related(t) }
                  .controlSize(.small).disabled(w.scanning)
                Button {
                  FinderActions.open(t.cwd)
                } label: {
                  Image(systemName: "folder")
                }.controlSize(.small).help(L("在访达中打开", "Open in Finder"))
              }
              Button {
                let name =
                  ["Codex": "ChatGPT", "DeepSeek": "DeepSeek Harness"][t.source] ?? t.name
                if !NSWorkspace.shared.open(
                  URL(fileURLWithPath: "/Applications/" + name + ".app"))
                {
                  ask(t.name, L("请从应用程序打开", "Open manually from Applications"))
                }
              } label: {
                Image(systemName: "arrow.up.forward.app")
              }.controlSize(.small).help(L("打开应用", "Open app"))
              if ["ended", "unknown", "failed", "interrupted"].contains(t.status) {
                Button {
                  w.poll(["dismiss", t.key])
                } label: {
                  Image(systemName: "xmark")
                }.controlSize(.small).disabled(w.changing).help(L("移出看板", "Dismiss"))
              }
            }
          }
          .padding(.horizontal, 12).padding(.vertical, 11)
        }
        .background(.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        .overlay(
          RoundedRectangle(cornerRadius: 12)
            .strokeBorder(t.group == 1 ? Color.orange.opacity(0.32) : Color.primary.opacity(0.06), lineWidth: 1))
      }
    }
  }

  private func taskGuideStep(
    _ num: String, _ icon: String, _ color: Color, _ title: String, _ subtitle: String
  ) -> some View {
    HStack(spacing: 9) {
      ZStack {
        Circle().fill(color.opacity(0.15)).frame(width: 34, height: 34)
        Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(color)
      }
      VStack(alignment: .leading, spacing: 1) {
        Text("\(num). \(title)").font(.caption.weight(.semibold)).lineLimit(1)
        Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer(minLength: 0)
    }
    .padding(10)
    .frame(minWidth: 0, maxWidth: .infinity)
    .background(color.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
  }
}
