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
  var selectable: Bool { directory || ["tools","logs","crash","extension"].contains(kind) }
  var title: String {
    switch kind {
    case "offline": return L("离线网页资源 · 需确认","Offline web data · confirm")
    case "cache": return L("普通浏览器缓存 · 可重建","Browser cache · rebuildable")
    case "logs": return L("旧日志","Old logs")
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
                   "WorkBuddy":["WorkBuddy",".workbuddy"],"WorkBuddy AI":["WorkBuddy AI",".workbuddy-ai"]]
    return (aliases[app] ?? [app]).contains { s in
      let a = s.lowercased()
      return ps.contains("/\(a).app/") || ps.contains("/\(a)/") || ps.contains("/\(a)\n") || ps.contains("\n\(a)\n")
    }
  }

  // Only the in-process sheet can initiate a transfer. No remote, CLI or scheduled removal.
  func recycle(_ selected: Set<String>, offline: Bool, tools: Bool) throws -> String {
    let live = try Self.load()
    guard let opened = openPaths() else { throw CocoaError(.fileReadUnknown) }
    return try transfer(selected, offline: offline, tools: tools, live: live, base: home, opened: opened,
      cutoff: Date().timeIntervalSince1970 - 45*86400, processes: Self.processes) { stage in
        try fm.trashItem(at: stage, resultingItemURL: nil)
      }
  }
  func transfer(_ selected: Set<String>, offline: Bool, tools: Bool = false, live: Self, base: String, opened: Set<String>,
                cutoff: Double, processes: () throws -> String, recycle: (URL) throws -> Void) throws -> String {
    let stage = url(base).appendingPathComponent("AgentSweep-Review-" + UUID().uuidString)
    var moved = [(String, String)](), total: Int64 = 0
    var started = false
    let index = Dictionary(grouping: live.groups, by: \.id)
    let volume = metadata(base)?.st_dev
    do {
      for g in groups where g.selectable && (g.kind != "offline" || offline) && (g.kind != "tools" || tools) {
        guard let fresh = index[g.id]?.first, g.root.hasPrefix(base + "/"), safePath(g.root),
          g.entries.contains(where: { selected.contains($0.path) }) else { continue }
        let byPath = Dictionary(grouping: fresh.entries, by: \.path)
        var checkAfter = Date.distantPast
        for item in g.entries where selected.contains(item.path) {
          let p = item.path
          guard let current = byPath[p]?.first, item.matches(current), p.hasPrefix(g.root + "/"),
            safePath(p), !opened.contains(p), let st = metadata(p), st.st_uid == getuid(), st.st_dev == volume
          else { continue }
          var cacheMark: Mark?
          if g.directory {
            guard !opened.contains(where: { $0.hasPrefix(p + "/") }), st.st_mode & S_IFMT == S_IFDIR,
              let m = measure(p,.cache), m.safe, m.size == item.size, m.count == item.count else { continue }
            cacheMark = m
          } else {
            guard item.unchangedFile(st,cutoff: cutoff) else { continue }
          }
          if g.directory || Date() >= checkAfter {
            if Self.active(g.app, try processes()) { break }
            checkAfter = Date().addingTimeInterval(0.5)
          }
          // The app check can itself take time. Recheck the complete cache tree,
          // including same-size changes, immediately before staging.
          if let cacheMark, measure(p,.cache) != cacheMark { continue }
          if !g.directory {
            guard let final = metadata(p), item.unchangedFile(final,cutoff:cutoff) else { continue }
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
    if moving {
      guard !chosen.isEmpty, snapshot != nil else { return }
      if offline && ask(L("确认移走离线网页资源？","Remove offline web data?"),
        L("页面可能无法离线打开，联网后可能重新下载。","Offline pages may be unavailable until downloaded again."),
        [L("取消","Cancel"), L("继续","Continue")]) != 1 { return }
      if tools && ask(L("确认移走工具输出？","Move tool results?"),
        L("超过 45 天也可能仍有用。旧会话引用的详细结果可能无法再次打开。需要回看时，请保留这些文件。",
          "Older chats may still link to these results. Keep them if you need to reopen details."),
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
        do { note = try snapshot.recycle(chosen,offline:offline,tools:tools) }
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
      Text(L("工具输出、日志、崩溃记录和快照按 45 天未用筛选。网页缓存不限时间。点击分组展开明细，确认前请退出对应应用。",
             "Tool output, logs, dumps and snapshots use 45 days of inactivity. Web caches have no age limit. Expand to inspect. Quit the apps first."))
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
