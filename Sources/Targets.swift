import AppKit
import CryptoKit

let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser.path
let tempRoot = fm.temporaryDirectory.resolvingSymlinksInPath().path
let slideRoot = tempRoot + "/workbuddy-editor-sdk-sandbox/tmp/slide"
let snapshotRoot = tempRoot + "/slidep-file-snapshots"
let workIDs = ["com.tencent.workbuddy.mac", "com.workbuddy.workbuddy-ai"]
let shared = "wb.presentation"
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
    NSWorkspace.shared.runningApplications.contains { app in
      if id == shared { return workIDs.contains(app.bundleIdentifier ?? "") }
      return app.bundleIdentifier == id || (!self.app.isEmpty && app.bundleURL?.path == self.app)
    }
  }
}
let defaults: [Agent] = [
  Agent(id: shared, name: "WorkBuddy · PPT", limit: 5),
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
}
struct Prefs: Codable {
  var agents = defaults
  var ignored: [String] = []
  var history = [String: [Sample]]()
  var log = [String]()
  var importedAssistant: Bool?
  var recentTrash = [String]()
  var total = 10, growth = 5, low = 50, interval = 10
  var discovery = true
  var snooze = [String: Date]()
}
enum Kind { case watch, cache, logs, slides, snapshots }
struct Root {
  let path: String, title: String, kind: Kind
}
func candidates(_ a: Agent) -> [Root] {
  var list = [Root]()
  func add(_ path: String, _ title: String, _ kind: Kind = .watch) {
    list.append(Root(path: path, title: title, kind: kind))
  }
  var names = [String]()
  if !a.app.isEmpty { names = [url(a.app).deletingPathExtension().lastPathComponent, a.id] }
  switch a.id {
  case shared:
    add(slideRoot, L("编辑素材 · 两版共用", "Slide assets · shared"), .slides)
    add(snapshotRoot, L("历史快照 · 两版共用", "Snapshots · shared"), .snapshots)
  case workIDs[0], workIDs[1]:
    let base = home + (a.id == workIDs[0] ? "/.workbuddy" : "/.workbuddy-ai")
    add(base + "/cache", L("运行缓存", "Runtime cache"))
    add(base + "/editor-sdk-static-cache", L("编辑器静态资源", "Editor assets"))
    add(base + "/logs", L("运行日志", "Logs"), .logs)
    add(base + "/editor-sdk-backup", L("编辑器备份", "Editor backup"))
    add(base + "/knowledge-upload-tmp", L("上传暂存", "Pending uploads"))
  case "com.openai.codex":
    names.append("Codex")
    add(home + "/.codex/cache", L("模型与工具缓存", "Model & tool cache"))
    add(home + "/.codex/log", L("运行日志", "Logs"), .logs)
  case "com.bot.pc.doubao":
    let d = home + "/Library/Application Support/Doubao/"
    add(d + "sdk_storage/log", L("运行日志", "Logs"), .logs)
    add(d + "gecko_cache", L("资源缓存", "Resources"))
    add(d + "update/update_download", L("更新包", "Updates"))
    add(d + "ClipboardTemp", L("剪贴板暂存", "Clipboard staging"))
  case "com.google.antigravity":
    names += ["Antigravity IDE", "antigravity", "com.google.antigravity-ide"]
    add(home + "/.gemini/antigravity/cache", L("运行缓存", "Runtime cache"))
    add(home + "/.gemini/antigravity/log", L("运行日志", "Logs"), .logs)
  case "com.deepseek.dsh":
    names += ["@deepseek-ai/dsh-desktop", "dsh-desktop"]
    add(home + "/Library/Caches/@deepseek-aidsh-desktop-updater", L("桌面更新包", "Desktop updates"))
  default: break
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
    id: id, name: url(path).deletingPathExtension().lastPathComponent, app: path, mode: 0,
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
      if hints.contains(where: key.contains) {
        result.append(a)
        seen.insert(a.id)
      }
    }
  }
  return result.sorted { $0.name < $1.name }
}
