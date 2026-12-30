import CryptoKit
import SwiftUI

enum DiskSignal {
  static func level(_ size: Int64, _ day: Int64) -> Int {
    if size >= 5 * GB { return 2 }
    return size >= 3 * GB || day >= 500_000_000 ? 1 : 0
  }
}

struct DeepItem: Decodable, Identifiable {
  let path, stamp: String
  let size, latest: Int64
  let count: Int
  var id: String { path }
  func matches(_ current: Self) -> Bool {
    path == current.path && size == current.size && count == current.count && stamp == current.stamp
  }
  func unchangedFile(_ s: stat, cutoff: Double) -> Bool {
    let mt = Int64(s.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(s.st_mtimespec.tv_nsec)
    return (s.st_mode & S_IFMT) == S_IFREG && s.st_nlink == 1
      && "\(s.st_dev):\(s.st_ino):\(s.st_size):\(mt):\(s.st_ctimespec.tv_sec):\(s.st_ctimespec.tv_nsec)" == stamp
      && Double(max(s.st_mtimespec.tv_sec,s.st_atimespec.tv_sec,s.st_birthtimespec.tv_sec)) < cutoff
      && spotlightLastUsed(path) < cutoff
  }
}
struct DeepGroup: Decodable, Identifiable {
  let app, kind, root: String
  let entries: [DeepItem]
  var id: String { app + "|" + kind + "|" + root }
  var directory: Bool { kind == "offline" || kind == "cache" }
  var selectable: Bool {
    directory || ["tools", "logs", "crash", "extension", "models", "updates", "backups"].contains(kind)
  }
  var title: String {
    switch kind {
    case "offline": return L("离线网页资源 · 需确认","Offline web data · confirm")
    case "cache": return L("普通浏览器缓存 · 可重建","Browser cache · rebuildable")
    case "logs": return L("旧日志（7 天+）","Old logs (7d+)")
    case "updates": return L("历史更新安装包 · 可重建","Old update packages · rebuildable")
    case "backups": return L("过程备份与工作树 · 需确认","Undo backups & worktrees · confirm")
    case "models": return L("长期未用本地模型 · 可重下","Unused local models · re-downloadable")
    case "tools": return L("工具输出 · 旧会话可能丢失详情","Tool output · older chats may lose details")
    case "crash": return L("崩溃转储","Crash dumps")
    case "extension": return L("已弃用的扩展安装包","Discarded extension packages")
    default: return L("历史快照 · 仅查看","Recovery snapshots · protected")
    }
  }
}
struct DeepReport: Decodable {
  let groups: [DeepGroup]
  let skipped: Int
  let limited: Bool
  static func load() throws -> DeepReport {
    let p = Process(), pipe = Pipe()
    guard let base = Bundle.main.executableURL?.deletingLastPathComponent() else { throw CocoaError(.fileNoSuchFile) }
    p.executableURL = base.appendingPathComponent("agentsweep-core")
    p.arguments = ["deep-review","45"]
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    try p.run()
    let d = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
    return try JSONDecoder().decode(Self.self, from: d)
  }
  static func processes() throws -> String {
    let p = Process(), pipe = Pipe()
    p.executableURL = url("/bin/ps")
    p.arguments = ["-axo","comm="]
    p.standardOutput = pipe
    try p.run()
    let d = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0, !d.isEmpty else { throw CocoaError(.fileReadUnknown) }
    return String(decoding: d, as: UTF8.self).lowercased()
  }
  static func active(_ app: String, _ ps: String) -> Bool {
    let aliases = ["Antigravity":["Antigravity","Antigravity IDE"], "Gemini":["Gemini","Google Gemini"], "Codex":["ChatGPT","Codex"], "@deepseek-ai/dsh-desktop":["DeepSeek Harness","dsh-desktop"],
                   "DeepSeek Harness":["DeepSeek Harness","dsh-desktop","dsh"], "Doubao":["Doubao","豆包"],
                   "Ollama":["Ollama","ollama"],
                   "WorkBuddy":["WorkBuddy",".workbuddy"],"WorkBuddy AI":["WorkBuddy AI",".workbuddy-ai"]]
    return (aliases[app] ?? [app]).contains { s in
      let a = s.lowercased()
      return ps.contains("/\(a).app/") || ps.contains("/\(a)/") || ps.contains("/\(a)\n") || ps.contains("\n\(a)\n")
    }
  }

  // Only the in-process sheet can initiate a transfer. No remote, CLI or scheduled removal.
  private struct BundleSnap: Equatable {
    let size: Int64
    let count: Int
    let hash: Data
  }
  /// 校验目录型更新包/备份/工作树的完整快照；不跟随符号链接，允许硬链接。
  private static func bundleSnapshot(_ path: String, volume: dev_t) -> BundleSnap? {
    guard safePath(path), let rootSt = metadata(path), (rootSt.st_mode & S_IFMT) == S_IFDIR,
      rootSt.st_dev == volume, rootSt.st_uid == getuid()
    else { return nil }
    var size: Int64 = 0
    var count = 0
    var h = SHA256()
    let uid = getuid()
    func walk(_ p: String) -> Bool {
      guard let st = metadata(p), st.st_dev == volume, st.st_uid == uid else { return false }
      let mode = st.st_mode & S_IFMT
      let key = "\(p.utf8.count):\(p)"
      h.update(data: Data(key.utf8))
      if mode == S_IFLNK {
        guard let target = try? fm.destinationOfSymbolicLink(atPath: p) else { return false }
        h.update(data: Data("L|\(target)|\(st.st_mtimespec.tv_sec):\(st.st_mtimespec.tv_nsec)".utf8))
        count += 1
        return true
      }
      if mode == S_IFDIR {
        h.update(data: Data("D|\(st.st_mtimespec.tv_sec):\(st.st_mtimespec.tv_nsec)".utf8))
        guard p.utf8.count <= 3500, p.split(separator: "/").count <= 128,
          let files = try? fm.contentsOfDirectory(atPath: p)
        else { return false }
        for f in files.sorted() {
          if !walk(p + "/" + f) { return false }
        }
        return true
      }
      if mode == S_IFREG {
        h.update(data: Data("F|\(st.st_dev):\(st.st_ino):\(st.st_size):\(st.st_mtimespec.tv_sec):\(st.st_mtimespec.tv_nsec):\(st.st_ctimespec.tv_sec):\(st.st_ctimespec.tv_nsec):\(st.st_nlink)".utf8))
        size += Int64(st.st_blocks) * 512
        count += 1
        return true
      }
      return false
    }
    guard walk(path), size > 0 else { return nil }
    return BundleSnap(size: size, count: count, hash: Data(h.finalize()))
  }

  func recycle(_ selected: Set<String>, offline: Bool, tools: Bool, models: Bool = false, backups: Bool = false) throws -> String {
    let live = try Self.load()
    guard let opened = openPaths() else { throw CocoaError(.fileReadUnknown) }
    return try transfer(selected, offline: offline, tools: tools, models: models, backups: backups, live: live, base: home, opened: opened,
      cutoff: Date().timeIntervalSince1970 - 45*86400, processes: Self.processes) { stage in
        try fm.trashItem(at: stage, resultingItemURL: nil)
      }
  }
  func transfer(_ selected: Set<String>, offline: Bool, tools: Bool = false, models: Bool = false, backups: Bool = false, live: Self, base: String, opened: Set<String>,
                cutoff: Double, processes: () throws -> String, recycle: (URL) throws -> Void) throws -> String {
    let stage = url(base).appendingPathComponent("AgentSweep-Review-" + UUID().uuidString)
    var moved = [(String, String)](), total: Int64 = 0
    var started = false
    let index = Dictionary(grouping: live.groups, by: \.id)
    let volume = metadata(base)?.st_dev
    let nowTs = Date().timeIntervalSince1970
    do {
      for g in groups where g.selectable
        && (g.kind != "offline" || offline)
        && (g.kind != "tools" || tools)
        && (g.kind != "models" || models)
        && (g.kind != "backups" || backups)
      {
        let groupCutoff: Double = {
          if cutoff <= 0 || cutoff > nowTs { return cutoff }
          if g.kind == "updates" { return nowTs + 3600 }
          if ["logs", "backups"].contains(g.kind) { return max(cutoff, nowTs - 7 * 86400) }
          return cutoff
        }()
        guard let fresh = index[g.id]?.first, g.root.hasPrefix(base + "/"), safePath(g.root),
          g.entries.contains(where: { selected.contains($0.path) }) else { continue }
        let byPath = Dictionary(grouping: fresh.entries, by: \.path)
        var checkAfter = Date.distantPast
        for item in g.entries where selected.contains(item.path) {
          let p = item.path
          guard let current = byPath[p]?.first, item.matches(current), p.hasPrefix(g.root + "/"),
            safePath(p), !opened.contains(p), let st = metadata(p), st.st_uid == getuid(), st.st_dev == volume
          else { continue }
          let isDirItem = (st.st_mode & S_IFMT) == S_IFDIR
          var cacheMark: Mark?
          var bundleSnap: BundleSnap?
          if g.directory {
            guard !opened.contains(where: { $0.hasPrefix(p + "/") }), isDirItem,
              let m = measure(p,.cache), m.safe, m.size == item.size, m.count == item.count else { continue }
            cacheMark = m
          } else if isDirItem {
            guard ["updates", "backups"].contains(g.kind),
              !opened.contains(where: { $0.hasPrefix(p + "/") }),
              let snap = Self.bundleSnapshot(p, volume: st.st_dev),
              snap.size == item.size, snap.count == item.count,
              g.kind != "backups" || spotlightLastUsed(p) < groupCutoff
            else { continue }
            bundleSnap = snap
          } else {
            guard item.unchangedFile(st, cutoff: groupCutoff) else { continue }
          }
          if g.directory || isDirItem || Date() >= checkAfter {
            if Self.active(g.app, try processes()) { break }
            checkAfter = Date().addingTimeInterval(0.5)
          }
          // The app check can itself take time. Recheck the complete cache tree,
          // including same-size changes, immediately before staging.
          if let cacheMark, measure(p,.cache) != cacheMark { continue }
          if let bundleSnap, Self.bundleSnapshot(p, volume: st.st_dev) != bundleSnap { continue }
          if !g.directory && !isDirItem {
            guard let final = metadata(p), item.unchangedFile(final, cutoff: groupCutoff) else { continue }
          }
          if !started {
            try fm.createDirectory(at: stage, withIntermediateDirectories: false)
            started = true
          }
          let dest = stage.appendingPathComponent("Home_" + String(p.dropFirst(base.count+1)))
          try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
          guard safePath(dest.deletingLastPathComponent().path), safePath(p), let last = metadata(p),
            last.st_ino == st.st_ino, last.st_dev == st.st_dev,
            last.st_ctimespec.tv_sec == st.st_ctimespec.tv_sec, last.st_ctimespec.tv_nsec == st.st_ctimespec.tv_nsec
          else { continue }
          try fm.moveItem(atPath:p,toPath:dest.path)
          moved.append((p,dest.path))
          total += item.size
        }
      }
      if started {
        let manifest = moved.map { ["original": $0.0,"relative":String($0.1.dropFirst(stage.path.count+1))] }
        try JSONEncoder().encode(manifest).write(to:stage.appendingPathComponent("restore.json"),options:.atomic)
        try recycle(stage)
      }
    } catch {
      if !started { throw error }
      for (src,dst) in moved.reversed() where metadata(src) == nil && safePath(dst) && safePath(url(src).deletingLastPathComponent().path) {
        try? fm.moveItem(atPath: dst,toPath: src)
      }
      return L("移入失败，已尝试还原，检查暂存目录：","Transfer failed. Attempted rollback. Check ") + stage.path
    }
    let n = selected.count - moved.count
    return L("移入废纸篓 \(moved.count) 项，\(bytes(total))。跳过 \(n) 项（运行中、占用或已变化）。",
             "Recycled \(moved.count) items, \(bytes(total)). Skipped \(n) busy or changed items.")
  }
}

struct DeepReviewSheet: View {
  @ObservedObject var m: Model
  @State private var selected = Set<String>()
  @State private var expanded = Set<String>()
  @State private var working = false
  @State private var message = ""
  @Environment(\.dismiss) private var dismiss

  private func run(_ moving: Bool) {
    let chosen = selected
    let snapshot = m.deepReport
    let groups = snapshot?.groups.filter { g in g.entries.contains { chosen.contains($0.path) } } ?? []
    let offline = groups.contains { $0.kind == "offline" }
    let tools = groups.contains { $0.kind == "tools" }
    let models = groups.contains { $0.kind == "models" }
    let backups = groups.contains { $0.kind == "backups" }
    if moving {
      guard !chosen.isEmpty, snapshot != nil else { return }
      if offline && ask(L("确认移走离线网页资源？","Remove offline web data?"),
        L("页面可能无法离线打开，联网后可能重新下载。","Offline pages may be unavailable until downloaded again."),
        [L("取消","Cancel"), L("继续","Continue")]) != 1 { return }
      if tools && ask(L("确认移走工具输出？","Move tool results?"),
        L("超过 45 天也可能仍有用。旧会话引用的详细结果可能无法再次打开。需要回看时，请保留这些文件。",
          "Older chats may still link to these results. Keep them if you need to reopen details."),
        [L("取消","Cancel"), L("继续","Continue")]) != 1 { return }
      if models && ask(L("确认移走长期未用的本地模型？","Move unused local models?"),
        L("包含 Ollama / HuggingFace / Whisper 离线权重文件（可随时通过 ollama pull 等重新下载）。请先从菜单栏彻底退出 Ollama！",
          "Includes Ollama / HuggingFace / Whisper model blobs (re-downloadable anytime). Quit Ollama from the menu bar first."),
        [L("取消","Cancel"), L("继续","Continue")]) != 1 { return }
      if backups && ask(L("确认移走过程备份或工作树？","Move undo backups or worktrees?"),
        L("移走 modify_backup_v2 / editor-sdk-backup / 旧 worktrees 后将无法回退对应历史改稿，但不会影响历史对话、长期记忆（MEMORY.md）或已保存的正式文件。",
          "Undo history or worktrees will move to Trash. Chat history, MEMORY.md, and saved files remain intact."),
        [L("取消","Cancel"), L("继续","Continue")]) != 1 { return }
      let names = Set(groups.map(\.app)).sorted().joined(separator:", ")
      guard ask(L("移入废纸篓 \(chosen.count) 项？","Move \(chosen.count) items to Trash?"),
        names + "\n" + L("请先退出相关应用。清理缓存后首次加载可能变慢。原路径清单保存在废纸篓的 AgentSweep-Review 文件夹中。",
                          "Quit the apps first. Caches may take time to rebuild. Original paths are recorded inside AgentSweep-Review in Trash."),
        [L("取消","Cancel"),L("移入废纸篓","Move to Trash")]) == 1 else { return }
    }
    working = true
    message = moving ? L("正在复查文件与应用状态…","Rechecking files and applications…") : L("正在扫描…","Scanning…")
    DispatchQueue.global(qos:.utility).async {
      var note = ""
      if moving, let snapshot {
        do { note = try snapshot.recycle(chosen,offline:offline,tools:tools,models:models,backups:backups) }
        catch { note = L("无法复核，未执行清理。","Recheck failed. No cleanup performed.") }
      }
      let next = try? DeepReport.load()
      DispatchQueue.main.async {
        m.deepReport = next
        m.deepDate = Date()
        selected.removeAll()
        expanded.removeAll()
        message = note + (next == nil ? L(" 扫描失败，请重试。"," Scan failed. Retry.") : "")
        working = false
      }
    }
  }
  private func heading(_ group: DeepGroup) -> some View {
    let paths = Set(group.entries.map(\.path))
    let checked = paths.intersection(selected).count
    return HStack {
      if group.selectable {
        Toggle("", isOn:Binding(get:{ checked == paths.count },set:{ all in
          if all { selected.formUnion(paths) } else { selected.subtract(paths) }
        })).labelsHidden().toggleStyle(.checkbox)
      } else { Image(systemName:"lock.fill").foregroundStyle(.secondary) }
      Button {
        if !expanded.insert(group.id).inserted { expanded.remove(group.id) }
      } label: {
        HStack {
          Image(systemName:expanded.contains(group.id) ? "chevron.down" : "chevron.right").frame(width:12)
          VStack(alignment:.leading, spacing:3) {
            Text(group.app + " · " + group.title).fontWeight(.medium)
            Text(group.root.replacingOccurrences(of:home,with:"~")).font(.caption).foregroundStyle(.secondary)
              .lineLimit(1).truncationMode(.middle).help(group.root)
          }
          Spacer()
          Text("\(checked)/\(paths.count)").monospacedDigit().foregroundStyle(.secondary)
          Text(bytes(group.entries.reduce(0){$0+$1.size})).monospacedDigit().frame(width:92,alignment:.trailing)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
    }.padding(.vertical,5)
  }
  private func row(_ item: DeepItem, _ group: DeepGroup) -> some View {
    HStack {
      if group.selectable {
        Toggle("",isOn:Binding(get:{ selected.contains(item.path) },set:{ on in
          if on { selected.insert(item.path) } else { selected.remove(item.path) }
        })).toggleStyle(.checkbox).labelsHidden()
      }
      Text(String(item.path.dropFirst(group.root.count+1))).lineLimit(1).truncationMode(.middle).help(item.path)
      Spacer()
      if !group.directory { Text(dateLabel(Date(timeIntervalSince1970:Double(item.latest)))).foregroundStyle(.secondary) }
      Text(bytes(item.size)).monospacedDigit()
      Button { NSWorkspace.shared.activateFileViewerSelecting([url(item.path)]) } label: { Image(systemName:"folder") }
    }.padding(.leading,32).font(.callout)
  }
  var body: some View {
    let groups = m.deepReport?.groups ?? []
    let size = groups.filter(\.selectable).flatMap(\.entries).filter{selected.contains($0.path)}.reduce(Int64(0)){$0+$1.size}
    VStack(alignment:.leading,spacing:12) {
      HStack {
        Text(L("深度清理 · 全部应用","Deep review · all apps")).font(.title2.bold())
        Spacer()
        if working { ProgressView().controlSize(.small) }
        Button(L("重新扫描","Rescan")) { run(false) }
      }
      Text(L("网页缓存与历史更新包不限时间，旧日志与过程备份/工作树按 7 天筛选，工具输出、本地模型和崩溃记录按 45 天未用筛选。点击分组展开明细，确认前请退出对应应用。",
             "Web caches & updates: all ages. Logs & backups/worktrees: 7d. Tool output, local models & crash dumps: 45d. Quit apps first."))
        .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      Divider()
      ScrollView {
        LazyVStack(alignment:.leading) {
          if groups.isEmpty && !working && m.deepReport != nil { Text(L("未发现匹配项目","No matches")) }
          ForEach(groups) { group in
            heading(group)
            if expanded.contains(group.id) { ForEach(group.entries) { item in row(item,group) } }
            Divider()
          }
        }
      }
      if let r = m.deepReport {
        Text(L("上次扫描 \(dateLabel(m.deepDate)) · 跳过 \(r.skipped) 项","Scanned \(dateLabel(m.deepDate)) · skipped \(r.skipped)") +
             (r.limited ? L(" · 仅显示前 5 万项"," · limited to 50,000") : "")).font(.caption).foregroundStyle(.secondary)
      }
      if !message.isEmpty { Text(message).textSelection(.enabled).fixedSize(horizontal:false,vertical:true) }
      Divider()
      HStack {
        Text(L("已选 \(selected.count) 项","\(selected.count) selected") + " · " + bytes(size))
        Spacer()
        Button(L("关闭","Close")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(L("移入废纸篓…","Move to Trash…")) { run(true) }.disabled(selected.isEmpty)
          .buttonStyle(.borderedProminent).tint(sea)
      }
    }.padding(20).frame(width:780,height:555).disabled(working).interactiveDismissDisabled(working)
      .onAppear { if m.deepReport == nil || Date().timeIntervalSince(m.deepDate) > 600 { run(false) } }
  }
}
