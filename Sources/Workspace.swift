import AppKit
import SwiftUI

struct RunInfo: Decodable, Identifiable {
  let key, source, status, cwd: String
  let time, start: Int
  let outputs: [String]
  var id: String { key }
  var name: String { source == "WorkBuddyAI" ? "WorkBuddy AI" : source }
  var label: String {
    switch status {
    case "ended": return L("本轮结束", "Turn ended")
    case "waiting": return L("等待确认", "Waiting")
    case "verify": return L("请检查授权", "Check approval")
    case "checking": return L("权限检查中", "Checking")
    case "interrupted": return L("已中断", "Interrupted")
    case "failed": return L("执行失败", "Failed")
    case "running": return L("执行中", "Running")
    default: return L("状态未知", "Unknown")
    }
  }
  var color: Color {
    switch status {
    case "waiting", "verify", "checking": return .orange
    case "failed", "interrupted": return .red
    case "running": return .blue
    case "ended": return sea
    default: return .secondary
    }
  }
  var folder: String { URL(fileURLWithPath: cwd).lastPathComponent }
}
struct ResultFile: Decodable, Identifiable {
  let path, detail: String
  let size: Int64
  let group: Int
  var id: String { path }
}
struct EngineReply: Decodable {
  var tasks: [RunInfo]?
  var enabled: [String]?
  var rows: [ResultFile]?
  var skipped, total: Int?
  var error: String?
}
let agents = ["Codex", "WorkBuddy", "WorkBuddyAI", "Antigravity", "DeepSeek"]
final class Workspace: ObservableObject {
  @Published var page = 0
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
      let tokens = Set(list.map { "\($0.key)-\($0.start)-\($0.status)-\($0.time)" })
      let fresh = list.filter { t in
        ["waiting", "ended", "failed", "interrupted", "verify"].contains(t.status)
          && !self.notices.contains("\(t.key)-\(t.start)-\(t.status)-\(t.time)")
          && Int(Date().timeIntervalSince1970) - t.time < 60
      }
      if self.initialized && args.first == "board", let t = fresh.first {
        self.notify?("\(t.name) · \(t.label)" + (fresh.count > 1 ? "  +\(fresh.count-1)" : ""))
      }
      self.notices = tokens
      self.tasks = list.sorted {
        (["waiting", "verify"].contains($0.status) ? 0 : 1, -$0.time) < (
          ["waiting", "verify"].contains($1.status) ? 0 : 1, -$1.time
        )
      }
      self.initialized = true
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
        explain + "\n"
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
  func search() {
    guard !folders.isEmpty, !scanning else { return }
    scanning = true
    rows = []
    info = L("扫描中…", "Scanning…")
    job = call(["scan", String(mode), query, String(since), String(until)] + folders) { r in
      self.job = nil
      self.scanning = false
      self.rows = r.rows ?? []
      let count = r.total ?? 0
      let skipped = r.skipped ?? 0
      self.info =
        r.error
        ?? L(
          "匹配 \(count) 项 · 显示 \(self.rows.count) 项 · 跳过 \(skipped) 项",
          "\(count) matches · \(self.rows.count) shown · \(skipped) skipped")
    }
  }
}
struct WorkspaceView: View {
  @ObservedObject var m: Model
  @ObservedObject var w: Workspace
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Picker("", selection: $w.page) {
          Text(L("缓存监控", "Storage")).tag(0)
          Text(L("任务看板", "Tasks")).tag(1)
          Text(L("文件搜索", "Files")).tag(2)
        }.pickerStyle(.segmented).labelsHidden().frame(width: 345)
        Spacer()
        if w.scanning { ProgressView().controlSize(.small) }
        Button {
          w.page = 1
        } label: {
          Label(
            L("\(w.tasks.count) 个会话", "\(w.tasks.count) sessions"), systemImage: "rectangle.stack")
        }.buttonStyle(.plain)
      }.padding(.horizontal, 20).padding(.vertical, 10)
      Divider()
      switch w.page {
      case 1: taskView
      case 2: FilesView(w: w)
      default: Dashboard(m: m)
      }
    }.frame(minWidth: 925, minHeight: 680).tint(sea)
  }
  var taskView: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(L("任务看板", "Task activity")).font(.title.bold())
        Spacer()
        Button(L("刷新", "Refresh")) { w.poll() }.disabled(w.changing)
      }
      Text(
        L(
          "选择要接入的应用。结束仅表示本轮停止，沙箱审批可能没有回调。",
          "Choose apps to connect. Ended means the turn stopped. Some approvals emit no events.")
      ).foregroundStyle(.secondary)
      HStack {
        ForEach(agents, id: \.self) { a in
          Button {
            w.toggle(a)
          } label: {
            Label(
              a == "WorkBuddyAI" ? "WorkBuddy AI" : a,
              systemImage: w.enabled.contains(a) ? "checkmark.circle.fill" : "plus.circle")
          }.disabled(w.changing).foregroundStyle(w.enabled.contains(a) ? sea : .secondary)
        }
      }
      if !w.problem.isEmpty { Text(w.problem).foregroundStyle(.orange) }
      Divider()
      if w.tasks.isEmpty {
        ContentUnavailableView(
          L("等待新任务", "Waiting for tasks"), systemImage: "bell.badge",
          description: Text(
            L(
              "接入后在原应用开启新会话。Codex 需要审核 Hooks。",
              "Start a new session after connecting. Review hooks in Codex.")))
      } else {
        ScrollView {
          LazyVStack(spacing: 10) {
            ForEach(w.tasks) { t in
              HStack(spacing: 14) {
                Circle().fill(t.color).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 5) {
                  Text(t.name + " · " + (t.cwd.isEmpty ? String(t.key.prefix(7)) : t.folder)).font(
                    .headline)
                  Text(dateLabel(Date(timeIntervalSince1970: Double(t.time))) + "   " + t.cwd)
                    .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(t.cwd)
                }
                Spacer()
                Badge(text: t.label, color: t.color)
                if !t.outputs.isEmpty {
                  Menu(L("写入记录", "Writes")) {
                    ForEach(t.outputs, id: \.self) { file in
                      Button(file) { FinderActions.open(file, fileAllowed: true) }
                    }
                  }.fixedSize()
                }
                if !t.cwd.isEmpty {
                  Button(L("同期文件", "Related files")) { w.related(t) }.disabled(w.scanning)
                  Button {
                    FinderActions.open(t.cwd)
                  } label: {
                    Image(systemName: "folder")
                  }
                }
                Button(L("打开应用", "Open app")) {
                  let name =
                    ["Codex": "ChatGPT", "DeepSeek": "DeepSeek Harness"][t.source] ?? t.name
                  if !NSWorkspace.shared.open(
                    URL(fileURLWithPath: "/Applications/" + name + ".app"))
                  {
                    ask(t.name, L("请从应用程序打开", "Open manually from Applications"))
                  }
                }
                if ["ended", "unknown", "failed", "interrupted"].contains(t.status) {
                  Button {
                    w.poll(["dismiss", t.key])
                  } label: {
                    Image(systemName: "xmark")
                  }.disabled(w.changing).help(L("移出看板", "Dismiss"))
                }
              }.padding(14).background(
                .secondary.opacity(0.075), in: RoundedRectangle(cornerRadius: 12))
            }
          }
        }
      }
      if w.protect {
        Text(
          L(
            "任务运行或状态未确认，已暂停自动清理。", "Automatic cleanup paused while tasks are active or unconfirmed."
          )
        ).font(.caption)
      }
    }.padding(24)
  }
}
