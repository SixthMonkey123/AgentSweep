import AppKit
import CryptoKit

let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser.path
let tempRoot = fm.temporaryDirectory.resolvingSymlinksInPath().path
let slideRoot = tempRoot + "/workbuddy-editor-sdk-sandbox/tmp/slide"
let snapshotRoot = tempRoot + "/slidep-file-snapshots"
let workIDs = ["com.tencent.workbuddy.mac", "com.workbuddy.workbuddy-ai"]
let shared = "wb.presentation"
let workspaceCacheID = "workspace.process-cache"
var workspaceCWDs = [String]()
let GB: Int64 = 1_000_000_000
func bytes(_ n: Int64) -> String {
  n == 0 ? "0 B" : ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
}
func url(_ path: String) -> URL { URL(fileURLWithPath: path) }
func kids(_ path: String) -> [String] { (try? fm.contentsOfDirectory(atPath: path)) ?? [] }
func isDir(_ path: String) -> Bool {
  var isd: ObjCBool = false
  return fm.fileExists(atPath: path, isDirectory: &isd) && isd.boolValue
}
struct Agent: Codable, Identifiable {
  var id: String
  var name: String
  var app: String = ""
  var limit: Int = 5
  var mode: Int = 1
  var extra: [String] = []
  var builtIn: Bool = true
  var running: Bool {
    if id == workspaceCacheID { return false }
    return NSWorkspace.shared.runningApplications.contains { app in
      if id == shared { return workIDs.contains(app.bundleIdentifier ?? "") }
      return app.bundleIdentifier == id || (!self.app.isEmpty && app.bundleURL?.path == self.app)
    }
  }
}
let defaults: [Agent] = [
  Agent(id: shared, name: "WorkBuddy · PPT", limit: 5),
  Agent(id: workspaceCacheID, name: L("工作区过程缓存", "Workspace Caches"), limit: 5, mode: 0),
  Agent(
    id: workIDs[0], name: L("WorkBuddy 国内版", "WorkBuddy CN"), app: "/Applications/WorkBuddy.app"),
  Agent(
    id: workIDs[1], name: L("WorkBuddy 国际版", "WorkBuddy Global"),
    app: "/Applications/WorkBuddy AI.app"),
  Agent(
    id: "com.bot.pc.doubao", name: L("豆包", "Doubao"), app: "/Applications/Doubao.app", limit: 3),
  Agent(id: "com.openai.codex", name: "Codex / ChatGPT", app: "/Applications/ChatGPT.app"),
  Agent(id: "com.google.antigravity", name: "Antigravity", app: "/Applications/Antigravity.app"),
  Agent(
    id: "com.deepseek.dsh", name: "DeepSeek Harness", app: "/Applications/DeepSeek Harness.app",
    limit: 3),
]
struct Sample: Codable {
  var date: Date
  var size: Int64
  // Old samples omit embedded browser caches. Keep them without reporting false growth.
  var includesBrowserCaches: Bool? = nil
  var includesAppStorage: Bool? = nil
  static func browserScope(_ id: String) -> Bool? {
    workIDs.contains(id) || id == "com.openai.codex" || VideoEditor(bundleID: id) != nil ? true : nil
  }
}
struct Prefs: Codable {
  var agents = defaults
  var ignored: [String] = []
  // Optional for settings written before users could stop built-in monitors.
  var stopped: [Agent]?
  var blockedIDs: Set<String> { Set(ignored + (stopped ?? []).map(\.id)) }

  mutating func stopMonitoring(_ id: String) {
    guard let index = agents.firstIndex(where: { $0.id == id }) else { return }
    let agent = agents.remove(at: index)
    stopped = (stopped ?? []).filter { $0.id != id } + [agent]
    history[id] = nil
    snooze["exit" + id] = nil
  }

  mutating func monitor(_ agent: Agent) {
    stopped?.removeAll { $0.id == agent.id }
    ignored.removeAll { $0 == agent.id }
    guard !agents.contains(where: { $0.id == agent.id }) else { return }
    // Restore only compiled-in write rules. Never resume automatic cleanup.
    var restored = defaults.first { $0.id == agent.id } ?? agent
    if !defaults.contains(where: { $0.id == agent.id }) {
      restored.builtIn = false
      restored.mode = 0
    }
    restored.extra = agent.extra
    restored.limit = min(500, max(1, agent.limit))
    if agent.mode == 0 { restored.mode = 0 }
    agents.append(restored)
  }
  mutating func normalizeMonitors() {
    let saved = agents
    let removed = Set((stopped ?? []).map(\.id))
    // Membership and locations of writable targets are compiled in.
    agents = defaults.filter { !removed.contains($0.id) }.map { canonical in
      var current = canonical
      if let old = saved.first(where: { $0.id == canonical.id }) {
        current.limit = min(500, max(1, old.limit))
        current.mode =
          canonical.id == workspaceCacheID
          ? 0
          : ((0...2).contains(old.mode) && canonical.id != shared
            ? old.mode : (old.mode == 0 ? 0 : 1))
        current.extra = old.extra
      }
      return current
    }
    var ids = Set(defaults.map(\.id))
    for var other in saved where !other.builtIn && !removed.contains(other.id) && ids.insert(other.id).inserted {
      if let editor = VideoEditor(bundleID: other.id), !other.app.isEmpty,
         other.name == url(other.app).deletingPathExtension().lastPathComponent {
        other.name = editor.displayName
      } else if let app = CommonApp.lookup(other.id), !other.app.isEmpty,
                other.name == url(other.app).deletingPathExtension().lastPathComponent {
        other.name = app.label
      }
      other.mode = 0
      agents.append(other)
    }
    // Preserve the user's monitor priority across canonical rule upgrades.
    let order = Dictionary(saved.enumerated().map { ($1.id, $0) }, uniquingKeysWith: min)
    agents.sort { order[$0.id, default: Int.max] < order[$1.id, default: Int.max] }
  }
  var history = [String: [Sample]]()
  var log = [String]()
  var usageLog: [UsageMessage]?
  var lastReadUsage: UUID?
  var importedAssistant: Bool?
  var recentTrash = [String]()
  var total = 10, growth = 5, low = 50, interval = 10
  var staleDays: Int?
  var staleLimitGB: Int?
  var customAgentCommand: String?
  var discovery = true
  var snooze = [String: Date]()
  var effectiveStaleDays: Int { staleDays ?? 45 }
  var effectiveStaleLimitGB: Int { staleLimitGB ?? 5 }
}
enum Kind { case watch, cache, logs, slides, snapshots }
struct Root {
  let path: String, title: String, kind: Kind
  var browserCache = false
  var appStorage = false
  var cacheTree = false
}

// Inspect only named cache leaves, never the surrounding profile, cookies or databases.
// Do not reuse the automatic cleanup policy of an ordinary desktop cache.
func browserCacheRoots(_ profile: String) -> [Root] {
  guard isDir(profile), safePath(profile) else { return [] }
  var result = [Root]()
  func collect(_ folder: String, _ label: String) {
    for (name, title) in desktopRules {
      let path = folder + "/" + name
      if isDir(path), safePath(path) {
        result.append(Root(path: path, title: label + " · " + title.trimmingCharacters(in: .whitespaces),
                           kind: .watch, browserCache: true))
      }
    }
    let offline = folder + "/Service Worker/CacheStorage"
    if isDir(offline), safePath(offline) {
      result.append(Root(path: offline, title: label + L(" · 网页离线缓存", " · Offline web cache"),
                         kind: .watch, browserCache: true))
    }
  }
  collect(profile, L("内置浏览器", "Embedded browser"))
  let partitions = profile + "/Partitions"
  if isDir(partitions), safePath(partitions) {
    for name in kids(partitions) {
      let folder = partitions + "/" + name
      if isDir(folder), safePath(folder) {
        collect(folder, L("浏览器分区", "Browser partition"))
      }
    }
  }
  return result
}
let processCacheDirNames: Set<String> = [
  ".build", "target", "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache",
  ".vite", ".nuxt", ".turbo", ".parcel-cache", ".cache", ".agentsweep",
  "scratch", "tmp", ".tmp", "DerivedData", "browser_evidence", "browser_sandbox",
  ".system_generated", "worktrees", "editor-sdk-backup", "knowledge-upload-tmp",
]

func workspaceProcessCacheRoots(cwds: [String]) -> [Root] {
  var result = [Root]()
  var seen = Set<String>()
  let unique = Array(Set(cwds.filter { !$0.isEmpty && $0 != "/" && $0 != home && isDir($0) })).sorted()
  for cwd in unique {
    let baseName = url(cwd).lastPathComponent
    for child in kids(cwd) where child != ".git" {
      let p1 = cwd + "/" + child
      guard isDir(p1) else { continue }
      let st1 = metadata(p1)
      if let s = st1, s.st_mode & S_IFMT == S_IFLNK { continue }
      if processCacheDirNames.contains(child) {
        if seen.insert(p1.lowercased()).inserted {
          result.append(Root(path: p1, title: "\(baseName) / \(child)", kind: .watch))
        }
        continue
      }
      if child == "node_modules" || child == ".next" {
        let sub = p1 + "/cache"
        if child == "node_modules" {
          let nsub = p1 + "/.cache"
          if isDir(nsub), seen.insert(nsub.lowercased()).inserted {
            result.append(Root(path: nsub, title: "\(baseName) / node_modules/.cache", kind: .watch))
          }
        } else if isDir(sub), seen.insert(sub.lowercased()).inserted {
          result.append(Root(path: sub, title: "\(baseName) / .next/cache", kind: .watch))
        }
        continue
      }
      // 最多向下一层扫描子项目过程缓存（如 Engine/target）
      for grand in kids(p1) where processCacheDirNames.contains(grand) {
        let p2 = p1 + "/" + grand
        guard isDir(p2) else { continue }
        if let s = metadata(p2), s.st_mode & S_IFMT == S_IFLNK { continue }
        if seen.insert(p2.lowercased()).inserted {
          result.append(Root(path: p2, title: "\(baseName) / \(child)/\(grand)", kind: .watch))
        }
      }
    }
  }
  return result
}

// The application bundle and its data directory can have different names.
// Only identify known data leaves. Never offer new locations for removal.
enum VideoEditor: String {
  case jianying = "JianyingPro", capcut = "CapCut"

  init?(bundleID: String) {
    switch bundleID.lowercased() {
    case "com.lemon.lvpro": self = .jianying
    case "com.lemon.lvoverseas", "com.lemon.capcut": self = .capcut
    default: return nil
    }
  }

  var displayName: String { self == .jianying ? L("剪映专业版", "Jianying Pro") : rawValue }
}

func appDataRoots(_ agent: Agent, userHome: String = home) -> [Root] {
  guard !agent.builtIn, !agent.app.isEmpty,
        agent.id.range(of: "^[a-zA-Z0-9_-]+([.][a-zA-Z0-9_-]+)+$", options: .regularExpression) != nil
  else { return [] }
  var result = [Root]()
  func watch(_ path: String, _ label: String) {
    guard isDir(path), safePath(path) else { return }
    result.append(Root(path: path, title: label, kind: .watch))
  }
  let library = userHome + "/Library"
  let sandbox = library + "/Containers/" + agent.id + "/Data"
  let editor = VideoEditor(bundleID: agent.id)
  let cache = L("应用缓存", "App cache")
  let logs = L("运行日志", "Logs")
  let web = L("网页缓存", "Web cache")
  func editorFolders(_ base: String) {
    guard isDir(base), safePath(base) else { return }
    watch(base + "/Cache", L("剪辑缓存", "Editing cache"))
    watch(base + "/Proxy", L("代理缓存", "Proxy cache"))
    watch(base + "/SupplysStore", L("素材资源 · 仅监控", "Resource library · watch only"))
    watch(base + "/Log", logs)
    watch(base + "/Logs", logs)
    for leaf in ["Cache", "GPUCache", "Code Cache", "ShaderCache", "GrShaderCache", "GraphiteDawnCache"] {
      watch(base + "/CEF/" + leaf, web + " · " + leaf)
    }
  }
  if let editor {
    for prefix in [userHome + "/Movies", library + "/Application Support"] {
      editorFolders(prefix + "/" + editor.rawValue + "/User Data")
    }
  }
  let appName = url(agent.app).deletingPathExtension().lastPathComponent
  var names: Set<String> = [appName, agent.id]
  if let editor { names.insert(editor.rawValue) }
  if let bundle = Bundle(path: agent.app), bundle.bundleIdentifier == agent.id {
    for key in ["CFBundleName", "CFBundleDisplayName", "CFBundleExecutable"] {
      if let name = bundle.object(forInfoDictionaryKey: key) as? String,
         name.count >= 2, !name.hasPrefix("."), !name.contains("/"), !name.contains("..") {
        names.insert(name)
      }
    }
  }
  for name in names.sorted() where !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") {
    let support = library + "/Application Support/" + name
    if name != appName && name != agent.id {
      watch(library + "/Caches/" + name, cache)
      watch(library + "/Logs/" + name, logs)
      for (leaf, title) in desktopRules { watch(support + "/" + leaf, title) }
    }
    for suffix in ["Default", "User Data/Default", "User Data"] {
      let profile = support + "/" + suffix
      guard isDir(profile), safePath(profile) else { continue }
      for (leaf, title) in desktopRules { watch(profile + "/" + leaf, title) }
    }
  }
  // Avoid asking for another app's protected container when external data is available.
  if result.isEmpty && isDir(sandbox) && safePath(sandbox) {
    watch(sandbox + "/Library/Caches", cache)
    watch(sandbox + "/Library/Logs", logs)
    if let editor {
      for prefix in ["/Movies/", "/Library/Application Support/"] {
        editorFolders(sandbox + prefix + editor.rawValue + "/User Data")
      }
    }
  }
  return result
}

func candidates(_ a: Agent) -> [Root] {
  var list = CommonApp.locations(for: a)
  func add(_ path: String, _ title: String, _ kind: Kind = .watch) {
    list.append(Root(path: path, title: title, kind: kind))
  }
  var names = [String]()
  if !a.app.isEmpty { names = [url(a.app).deletingPathExtension().lastPathComponent, a.id] }
  switch a.id {
  case shared:
    add(slideRoot, L("编辑素材 · 两版共用", "Slide assets · shared"), .slides)
    add(snapshotRoot, L("历史快照 · 两版共用", "Snapshots · shared"), .snapshots)
  case workspaceCacheID:
    list.append(contentsOf: workspaceProcessCacheRoots(cwds: workspaceCWDs))
  case workIDs[0], workIDs[1]:
    let base = home + (a.id == workIDs[0] ? "/.workbuddy" : "/.workbuddy-ai")
    list += browserCacheRoots(base + "/app/session")
    let compiled = base + "/app/CodeCache"
    if isDir(compiled), safePath(compiled) {
      list.append(Root(path: compiled, title: L("应用编译缓存", "App code cache"),
                       kind: .watch, browserCache: true))
    }
    add(base + "/cache", L("运行缓存", "Runtime cache"), .cache)
    add(base + "/editor-sdk-static-cache", L("编辑器静态资源", "Editor assets"), .cache)
    add(base + "/sessions", L("会话记录", "Sessions"))
    add(base + "/tmp", L("过程临时文件", "Temp files"), .cache)
    add(base + "/logs", L("运行日志", "Logs"), .logs)
    add(base + "/editor-sdk-backup", L("编辑器备份", "Editor backup"))
    add(base + "/knowledge-upload-tmp", L("上传暂存", "Pending uploads"), .cache)
    add(base + "/workspace", L("过程工作区", "Workspace"))
    add(base + "/projects", L("项目会话记录", "Projects"))
    add(home + (a.id == workIDs[0] ? "/WorkBuddy" : "/WorkBuddy AI"), L("历史工作区目录", "WorkBuddy history"))
  case "com.openai.codex":
    names.append("Codex")
    // Library/Caches/Codex is already covered by the application cache root.
    list += browserCacheRoots(home + "/Library/Application Support/Codex/Default")
    add(home + "/.codex/cache", L("模型与工具缓存", "Model & tool cache"), .cache)
    add(home + "/.codex/sessions", L("会话记录", "Sessions"))
    add(home + "/.codex/archived_sessions", L("归档会话", "Archived sessions"))
    add(home + "/.codex/tmp", L("过程临时文件", "Temp files"), .cache)
    add(home + "/.codex/worktrees", L("工作树缓存", "Worktrees"))
    add(home + "/.codex/log", L("运行日志", "Logs"), .logs)
  case "com.bot.pc.doubao":
    let d = home + "/Library/Application Support/Doubao/"
    add(d + "sdk_storage/log", L("运行日志", "Logs"), .logs)
    add(d + "gecko_cache", L("资源缓存", "Resources"), .cache)
    add(d + "update/update_download", L("更新包", "Updates"), .cache)
    add(d + "ClipboardTemp", L("剪贴板暂存", "Clipboard staging"), .cache)
  case "com.google.antigravity":
    names += ["Antigravity IDE", "antigravity", "com.google.antigravity-ide"]
    add(home + "/.gemini/antigravity/cache", L("运行缓存", "Runtime cache"), .cache)
    add(home + "/.gemini/antigravity/brain", L("会话产物与截图", "Session artifacts"))
    add(home + "/.gemini/antigravity/sidecar_data", L("后台任务数据", "Sidecar data"))
    add(home + "/.gemini/antigravity/recordings", L("录制缓存", "Recordings"))
    add(home + "/.gemini/antigravity/log", L("运行日志", "Logs"), .logs)
  case "com.deepseek.dsh":
    names += ["@deepseek-ai/dsh-desktop", "dsh-desktop"]
    add(home + "/Library/Caches/@deepseek-aidsh-desktop-updater", L("桌面更新包", "Desktop updates"), .cache)
    add(home + "/.dsh/sessions", L("会话记录", "Sessions"))
    add(home + "/.dsh/cache", L("运行缓存", "Runtime cache"), .cache)
    add(home + "/.dsh/tmp", L("过程临时文件", "Temp files"), .cache)
    add(home + "/.dsh/logs", L("运行日志", "Logs"), .logs)
  default:
    if a.id.lowercased().contains("ollama") || a.name.lowercased() == "ollama" {
      add(home + "/.ollama/models", L("本地大模型权重", "Local model weights"))
      add(home + "/.ollama/logs", L("运行日志", "Logs"), .logs)
      add(home + "/Library/Caches/com.electron.ollama", L("应用缓存", "App cache"), .cache)
      add(home + "/Library/Caches/Ollama", L("应用缓存", "App cache"), .cache)
    }
  }
  for name in names where !name.isEmpty && !name.contains("..") && !name.hasPrefix("/") {
    let support = home + "/Library/Application Support/" + name
    for (sub, title) in desktopRules.sorted(by: { $0.key < $1.key }) {
      add(support + "/" + sub, title, a.builtIn ? .cache : .watch)
    }
    add(home + "/Library/Caches/" + name, L("应用缓存", "App cache"))
    add(home + "/Library/Caches/" + name + ".ShipIt", L("更新暂存", "Update staging"))
    add(home + "/Library/Logs/" + name, L("应用日志", "App logs"), a.builtIn ? .logs : .watch)
    add(support + "/logs", L("运行日志", "Logs"), a.builtIn ? .logs : .watch)
  }
  list += appDataRoots(a)
  for p in a.extra { add(p, L("自选目录", "Custom folder")) }
  return list
}
// Port of agent-cleaner's deduplicate_nested_items. Keep the shallowest root.
func roots(_ agent: Agent) -> [Root] {
  var kept = [Root]()
  for r in candidates(agent).sorted(by: { $0.path.count < $1.path.count })
  where isDir(r.path) || r.kind == .slides || r.kind == .snapshots {
    let p = r.path.lowercased()
    if !kept.contains(where: {
      p == $0.path.lowercased() || p.hasPrefix($0.path.lowercased() + "/")
    }) {
      kept.append(r)
    }
  }
  return kept
}
func application(_ path: String) -> Agent? {
  guard path.hasSuffix(".app"), let id = Bundle(path: path)?.bundleIdentifier,
    id.range(of: "^[a-zA-Z0-9_-]+([.][a-zA-Z0-9_-]+)+$", options: .regularExpression) != nil,
    !sweepIDs.contains(id), id != Bundle.main.bundleIdentifier
  else { return nil }
  return Agent(
    id: id, name: VideoEditor(bundleID: id)?.displayName ?? CommonApp.lookup(id)?.label ?? url(path).deletingPathExtension().lastPathComponent,
    app: path, mode: 0,
    builtIn: false)
}
func discover(_ known: Set<String>) -> [Agent] {
  var result = [Agent]()
  var seen = known
  for a in communityAgents() where seen.insert(a.id).inserted { result.append(a) }
  let paths = ["/Applications", home + "/Applications"]
  for dir in paths {
    for name in kids(dir) where name.hasSuffix(".app") {
      guard let a = application(dir + "/" + name), !seen.contains(a.id) else { continue }
      let key = (name + " " + a.id).lowercased()
      let hints = [
        "claude", "openai", "copilot", "workbuddy", "deepseek", "antigravity", "gemini", "codex",
        "cursor", "trae", "windsurf", "doubao", "agent", "codebuddy", "opencode", "qoder", "ollama",
        "kimi", "豆包", "助手", "chatbot", "grok", "qwen", "千问", "perplexity", "chatglm", "通义",
        "cherry studio", "mistral", "lm studio", "openclaw", ".ai.", " ai.",
      ]
      if CommonApp.lookup(a.id) != nil || VideoEditor(bundleID: a.id) != nil || hints.contains(where: key.contains) {
        result.append(a)
        seen.insert(a.id)
      }
    }
  }
  return result.sorted { $0.name < $1.name }
}
