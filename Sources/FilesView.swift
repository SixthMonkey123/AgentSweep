import QuickLookThumbnailing
import SwiftUI

private struct SweepThumb: View {
  let path: String
  @State var picture: NSImage?
  var body: some View {
    Group {
      if let picture {
        Image(nsImage: picture).resizable().scaledToFit()
      } else {
        Image(systemName: "doc").foregroundStyle(.secondary)
      }
    }.frame(width: 68, height: 52).task(id: path) {
      let request = QLThumbnailGenerator.Request(
        fileAt: URL(fileURLWithPath: path), size: CGSize(width: 90, height: 66), scale: 2,
        representationTypes: .thumbnail)
      picture = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        .nsImage
    }
  }
}

struct FilesView: View {
  @ObservedObject var w: Workspace
  @State private var review: CopyReview?
  @State private var search: CopyReview.Search?
  @State private var judgeRequest: BatchJudgeRequest?

  var modeOrder: [Int] {
    var base = [0, 1, 7, 2, 3, 4, 6, 8]
    if w.since > 0 { base.append(5) }
    return base
  }
  var baseRows: [ResultFile] {
    guard (w.mode == 1 || w.mode == 7), !w.writer.isEmpty else { return w.rows }
    let paths = Set(w.tasks.filter { $0.source == w.writer }.flatMap(\.outputs))
    let groups = Set(w.rows.filter { paths.contains($0.path) }.map(\.group))
    return w.rows.filter { groups.contains($0.group) }
  }
  func guidanceMap(for sourceRows: [ResultFile]) -> [String: DuplicateGuidance] {
    guard canReviewGroup else { return [:] }
    let grouped = Dictionary(grouping: sourceRows.filter { $0.group > 0 }, by: \.group)
    var merged = [String: DuplicateGuidance]()
    for (_, groupRows) in grouped {
      let map = CopyReview.localGuidance(for: groupRows, exactBytes: w.mode == 1)
      for (k, v) in map { merged[k] = v }
    }
    return merged
  }
  var visibleRows: [ResultFile] {
    let base = baseRows
    let dupGuides = guidanceMap(for: base)
    return FileFilter.apply(
      rows: base,
      onlySelected: w.onlySelected,
      selectedPaths: w.selectedPaths,
      tierFilter: w.cacheTierFilter,
      categoryFilter: w.categoryFilter,
      extFilter: w.extFilter,
      aiVerdicts: w.aiVerdicts,
      dupGuides: dupGuides)
  }
  func resetScope(_ newFolders: [String]) {
    w.folders = newFolders
    w.rows = []
    w.selectedPaths.removeAll()
    w.aiVerdicts = [:]
    w.resetFilters()
    w.info = ""
    w.modeCache.removeAll()
  }
  var labels: [Int: String] {
    chinese
      ? [
        0: "名称路径", 1: "完全重复", 7: "相似重复", 2: "相似图片",
        3: "文档版本", 4: "相似视频", 6: "过程缓存", 8: "长期未用", 5: "同期文件",
      ]
      : [
        0: "Path", 1: "Exact", 7: "Similar", 2: "Images",
        3: "Documents", 4: "Videos", 6: "Cache", 8: "Stale", 5: "By time",
      ]
  }
  func modeVisual(_ m: Int) -> (icon: String, color: Color) {
    switch m {
    case 0: return ("magnifyingglass", .secondary)
    case 1: return ("doc.on.doc.fill", sea)
    case 7: return ("square.stack.3d.up.fill", .blue)
    case 2: return ("photo.on.rectangle.angled", .pink)
    case 3: return ("doc.text.fill", .indigo)
    case 4: return ("film.stack.fill", .red)
    case 6: return ("shippingbox.fill", .orange)
    case 8: return ("clock.badge.exclamationmark", .purple)
    default: return ("calendar.badge.clock", .cyan)
    }
  }
  func tip(for mode: Int) -> String {
    switch mode {
    case 0:
      return L(
        "按名称或路径检索，多个关键词用空格隔开。结果按修改时间排序。",
        "Search names and paths. Separate terms with spaces. Newest first.")
    case 1:
      return L(
        "已核对文件内容完全一致（硬链接仅显示一次）。点「复核」可查看包内信息并选任意 Agent 判断。",
        "Byte-verified matches. Hard links count once. Review with package inspection and any Agent.")
    case 7:
      return L(
        "按相似文件名/版本词干和同内容改名自动归组。点「复核」可提取文件包条目与内容摘要，并选任意 Agent 对比。",
        "Groups similar filenames, versions, and renamed identical files. Review inspects package contents.")
    case 2:
      return L(
        "比较图片指纹和平均颜色。Δ 越小越相近。", "Compares image fingerprints and average color. Lower Δ is closer.")
    case 3:
      return L(
        "按名称或文字相似度分组。点「复核」可查看内容摘要并选 Agent 协助判断保留版本。",
        "Groups by name or text. Δ lists differing positions. Review lets you inspect and ask an Agent.")
    case 4:
      return L(
        "需 FFmpeg。只比较前 60 秒的画面，每秒一帧，不含音频。",
        "Requires FFmpeg. Compares one frame per second for the first minute, without audio.")
    case 6:
      return L(
        "扫描工作目录中的过程缓存目录（.build / target / node_modules/.cache / __pycache__ / tmp / scratch / browser_sandbox 等）及临时日志文件，按体积降序排列。",
        "Finds build/agent process cache directories and loose temp/log files, sorted largest first.")
    case 8:
      return L(
        "同时核对本地应用打开记录（Spotlight / 访问时间）与 Agent 工具访问痕迹（Codex / Antigravity / WorkBuddy / DeepSeek / Claude），任一方近期打开过均不计入长期未用。",
        "Checks both macOS local app opens (Spotlight / access time) and Agent tool traces; recently opened files are excluded.")
    default:
      return L("按本轮起止时间匹配，可能包含其他任务的文件。", "Matches by time only. Other tasks may be included.")
    }
  }
  var canReviewGroup: Bool { w.mode == 1 || w.mode == 7 || w.mode == 3 }

  /// 计算可安全选中的待删路径：在重复/相似模式下确保每组至少保留 1 份。
  private func safeDeletableSelection(from candidates: [ResultFile]) -> Set<String> {
    guard canReviewGroup else { return Set(candidates.map(\.path)) }
    let allByGroup = Dictionary(grouping: w.rows.filter { $0.group > 0 }, by: \.group)
    var usedPerGroup = [Int: Int]()
    var picked = Set<String>()
    for r in candidates {
      if r.group > 0, let total = allByGroup[r.group]?.count {
        let used = usedPerGroup[r.group, default: 0]
        if used >= total - 1 { continue }
        usedPerGroup[r.group] = used + 1
      }
      picked.insert(r.path)
    }
    return picked
  }

  static func protectedParentReason(_ path: String) -> String? {
    let normalized = url(path).standardizedFileURL.path
    let rules: [String: String] = [
      home + "/.workbuddy": L("这是 WorkBuddy 顶层主目录（含记忆、数据库、登录态与运行本体）。请点进只清理 modify_backup_v2、editor-sdk-backup 或旧日志。", "WorkBuddy root folder (contains memory, DB, auth & runtime). Open and clean only inner caches."),
      home + "/.workbuddy-ai": L("这是 WorkBuddy AI 顶层主目录（含记忆、数据库、登录态与运行本体）。请点进只清理 modify_backup_v2 或旧日志。", "WorkBuddy AI root folder. Open and clean only inner caches."),
      home + "/.workbuddy/projects": L("这是 WorkBuddy 历史对话总目录，整删会清空所有对话记录。请打开文件夹，只删不需要的旧日期子目录。", "Contains all WorkBuddy chat transcripts. Open and remove only obsolete subdirs."),
      home + "/.workbuddy-ai/projects": L("这是 WorkBuddy AI 历史对话总目录，整删会清空所有对话记录。请打开文件夹，只删不需要的旧日期子目录。", "Contains all WorkBuddy AI chat transcripts. Open and remove only obsolete subdirs."),
      home + "/.workbuddy/workspace": L("这是 WorkBuddy 过程工作区父目录。请打开进 sessions/，只删各会话内的 modify_backup_v2 撤销快照。", "WorkBuddy workspace parent. Open sessions/ and delete only modify_backup_v2."),
      home + "/.workbuddy-ai/workspace": L("这是 WorkBuddy AI 过程工作区父目录。请打开进 sessions/，只删各会话内的 modify_backup_v2 撤销快照。", "WorkBuddy AI workspace parent. Open sessions/ and delete only modify_backup_v2."),
      home + "/WorkBuddy": L("这是 WorkBuddy 历史任务总目录（含活跃舆情监测脚本与数据）。切勿整目录删，请点进挑旧日期目录或浏览器 Cache 清理。", "WorkBuddy tasks root (contains active monitor data). Open and remove only old subdirs or Cache."),
      home + "/WorkBuddy AI": L("这是 WorkBuddy AI 历史任务总目录。切勿整目录删，请点进挑废弃旧日期目录清理。", "WorkBuddy AI tasks root. Open and remove only obsolete subdirs."),
      home + "/.codex": L("这是 Codex 顶层主目录（含配置、登录与历史记录）。请点进只清理旧缓存或 worktrees。", "Codex root folder. Open and clean only inner caches."),
      home + "/.codex/sessions": L("这是 Codex 历史对话总目录。请打开按需删除旧日期会话，勿整目录删。", "Codex sessions root. Open and remove only old sessions."),
      home + "/Library/Application Support/LarkShell": L("这是飞书本地账号与数据目录，整删会导致数据异常。请在飞书设置内清缓存或只清 ~/Library/Caches/LarkShell。", "Feishu data root. Clear caches via Feishu settings or ~/Library/Caches/LarkShell."),
      home + "/Library/Containers/com.tencent.xinWeChat": L("这是微信聊天记录与 PDF 报告存储目录，已受保护禁止整目录删除。", "WeChat messages & PDFs container; protected from deletion."),
      home + "/.workbuddy/MEMORY.md": L("这是 WorkBuddy 长期记忆文件，已受保护禁止删除。", "WorkBuddy long-term memory file; protected."),
      home + "/.workbuddy/workbuddy.db": L("这是 WorkBuddy 核心索引数据库，已受保护禁止删除。", "WorkBuddy core database; protected."),
    ]
    return rules[normalized]
  }

  func trashItem(_ row: ResultFile) {
    let p = row.path
    if let reason = FilesView.protectedParentReason(p) {
      ask(L("已拦截：核心父目录保护", "Protected parent folder"), "\(p)\n\n" + reason)
      return
    }
    guard safePath(p) else {
      w.info = L("路径无效或为符号链接，已跳过。", "Invalid path or symlink. Skipped.")
      return
    }
    let promptTitle = w.mode == 8
      ? L("将此长期未用文件移入废纸篓？", "Move this stale file to Trash?")
      : L("将此过程缓存移入废纸篓？", "Move this process cache to Trash?")
    let choice = ask(
      promptTitle,
      "\(p)\n\(bytes(row.size)) · \(row.detail)\n"
        + L("移入废纸篓后可随时放回，清空废纸篓才会释放空间。", "Recoverable from Trash until emptied."),
      [L("移入废纸篓", "Move to Trash"), L("取消", "Cancel")])
    guard choice == 0 else { return }
    do {
      try fm.trashItem(at: url(p), resultingItemURL: nil)
      w.rows.removeAll { $0.path == p }
      w.selectedPaths.remove(p)
      w.saveCurrentMode()
      w.info = L("已移入废纸篓：\(url(p).lastPathComponent)", "Moved to Trash: \(url(p).lastPathComponent)")
    } catch {
      w.info = L("移入废纸篓失败：", "Failed to move to Trash: ") + error.localizedDescription
    }
  }

  func batchTrashItems(_ items: [ResultFile]) {
    guard !items.isEmpty else { return }
    for r in items {
      if let reason = FilesView.protectedParentReason(r.path) {
        ask(L("已拦截：包含核心保护路径", "Protected path in selection"), "\(r.path)\n\n" + reason)
        return
      }
    }
    if canReviewGroup {
      let allByGroup = Dictionary(grouping: w.rows.filter { $0.group > 0 }, by: \.group)
      let selByGroup = Dictionary(grouping: items.filter { $0.group > 0 }, by: \.group)
      for (g, selRows) in selByGroup {
        if let allRows = allByGroup[g], selRows.count >= allRows.count {
          ask(
            L("至少需保留一份", "Keep at least one"),
            L(
              "重复组 #\(g) 不能全部删除，请至少取消勾选 1 份保留为主版本。",
              "Duplicate group #\(g) cannot be completely removed. Keep at least one copy."))
          return
        }
      }
    }
    let valid = items.filter { safePath($0.path) }
    guard !valid.isEmpty else {
      w.info = L("所选路径无效或为符号链接，已跳过。", "Selected paths are invalid or symlinks.")
      return
    }
    let totalBytes = valid.reduce(Int64(0)) { $0 + max(0, $1.size) }
    var preview = valid.prefix(5).map(\.path).joined(separator: "\n")
    if valid.count > 5 {
      preview += L("\n… 以及其余 \(valid.count - 5) 项", "\n… and \(valid.count - 5) more")
    }
    let choice = ask(
      L("将所选的 \(valid.count) 项移入废纸篓？", "Move \(valid.count) selected items to Trash?"),
      L("合计 \(bytes(totalBytes))\n", "Total \(bytes(totalBytes))\n")
        + preview
        + "\n"
        + L("移入废纸篓后可随时放回，清空废纸篓才会释放空间。", "Recoverable from Trash until emptied."),
      [L("移入废纸篓", "Move to Trash"), L("取消", "Cancel")])
    guard choice == 0 else { return }
    var moved = Set<String>()
    var skipped = items.count - valid.count
    for r in valid {
      do {
        try fm.trashItem(at: url(r.path), resultingItemURL: nil)
        moved.insert(r.path)
      } catch {
        skipped += 1
      }
    }
    if canReviewGroup {
      let remaining = w.rows.filter { !moved.contains($0.path) }
      let counts = Dictionary(grouping: remaining, by: \.group).mapValues(\.count)
      w.rows = remaining.filter { $0.group == 0 || counts[$0.group, default: 0] > 1 }
    } else {
      w.rows.removeAll { moved.contains($0.path) }
    }
    w.selectedPaths.subtract(moved)
    w.saveCurrentMode()
    w.info = L(
      "已批量移入废纸篓 \(moved.count) 项 · 跳过 \(skipped) 项。可从废纸篓放回。",
      "Moved \(moved.count) items to Trash · skipped \(skipped). Restore from Trash.")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      // 行 1：合并标题 + 内联搜索框 + 主操作 + 范围选择器，释放大块垂直空间
      HStack(spacing: 9) {
        Text(L("磁盘管理", "Disk Management")).font(.title3.bold()).fixedSize()
        TextField(
          w.mode == 6
            ? L("过滤词（如 build / tmp），留空全扫", "Filter (empty for all caches)")
            : w.mode == 8
              ? L("过滤词（如 dmg / pptx），留空全扫", "Filter (empty for all stale)")
              : L("文件名或路径，留空查全部", "Name or path, empty for all"),
          text: $w.query
        )
        .textFieldStyle(.roundedBorder)
        .onSubmit { w.search() }
        .disabled(w.scanning)
        if w.scanning {
          Button(L("停止", "Stop")) { if w.job?.isRunning == true { w.job?.terminate() } }
            .fixedSize()
        } else {
          Button(L("查找", "Search")) { w.search() }
            .buttonStyle(.borderedProminent).fixedSize()
        }
        let volumes = Workspace.mountedVolumes()
        Menu {
          Button {
            resetScope([])
          } label: {
            if w.folders.isEmpty {
              Label(L("用户目录", "Home"), systemImage: "checkmark")
            } else {
              Text(L("用户目录", "Home"))
            }
          }
          if !volumes.isEmpty {
            Divider()
            Section(L("外接盘符 / 卷宗", "Mounted drives")) {
              ForEach(volumes, id: \.path) { vol in
                let selected = w.folders.contains(vol.path)
                Button {
                  var next = w.folders
                  if selected {
                    next.removeAll { $0 == vol.path }
                  } else {
                    next.append(vol.path)
                  }
                  resetScope(next)
                } label: {
                  if selected {
                    Label(vol.name, systemImage: "checkmark")
                  } else {
                    Text(vol.name)
                  }
                }
              }
            }
          }
          Divider()
          Button(L("指定目录或盘符…", "Choose folder or drive…")) {
            let p = NSOpenPanel()
            p.canChooseDirectories = true
            p.canChooseFiles = false
            p.allowsMultipleSelection = true
            if p.runModal() == .OK {
              var next = w.folders
              for u in p.urls where !next.contains(u.path) { next.append(u.path) }
              resetScope(next)
            }
          }
          if !w.folders.isEmpty {
            Divider()
            ForEach(w.folders, id: \.self) { p in
              Button(L("移除 ", "Remove ") + p) {
                var next = w.folders
                next.removeAll { $0 == p }
                resetScope(next)
              }
            }
            Button(L("恢复用户目录", "Reset to home")) { resetScope([]) }
          }
        } label: {
          Label(
            w.scopeLabel,
            systemImage: w.folders.isEmpty ? "internaldrive" : "folder")
        }.fixedSize().disabled(w.scanning)
      }

      // 行 2：单行紧凑模式切换胶囊（悬停显示完整说明）
      HStack(spacing: 5) {
        ForEach(modeOrder, id: \.self) { m in
          let vis = modeVisual(m)
          let active = w.mode == m
          Button {
            w.switchMode(m)
          } label: {
            HStack(spacing: 4) {
              Image(systemName: vis.icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(active ? .white : vis.color)
              Text(labels[m] ?? "").minimumScaleFactor(0.75)
                .font(.system(size: 11, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? .white : .primary)
                .lineLimit(1)
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 6)
            .frame(minWidth: 0, maxWidth: .infinity)
            .background(
              active ? vis.color : vis.color.opacity(0.08),
              in: RoundedRectangle(cornerRadius: 8))
            .overlay(
              RoundedRectangle(cornerRadius: 8)
                .strokeBorder(active ? vis.color : vis.color.opacity(0.20), lineWidth: 1))
          }
          .buttonStyle(.plain)
          .disabled(w.scanning)
          .help(tip(for: m))
        }
      }
      Divider()
      if w.rows.isEmpty {
        let vis = modeVisual(w.mode)
        VStack(spacing: 14) {
          ZStack {
            Circle().fill(vis.color.opacity(0.11)).frame(width: 74, height: 74)
            Circle().strokeBorder(vis.color.opacity(0.32), lineWidth: 1.5).frame(width: 60, height: 60)
            Image(systemName: w.scanning ? "sparkle.magnifyingglass" : vis.icon)
              .font(.system(size: 26, weight: .semibold)).foregroundStyle(vis.color)
          }
          VStack(spacing: 4) {
            Text(
              w.info.isEmpty
                ? (labels[w.mode] ?? L("磁盘管理", "Disk Management"))
                : w.info
            ).font(.title3.bold()).multilineTextAlignment(.center)
            Text(tip(for: w.mode))
              .font(.callout).foregroundStyle(.secondary)
              .multilineTextAlignment(.center).frame(maxWidth: 560)
          }
          if w.mode == 8 {
            HStack(spacing: 10) {
              Menu(L("未打开：≥ \(w.staleDays) 天", "Untouched: \(w.staleDays)+ days")) {
                ForEach([7, 14, 30, 45, 60, 90], id: \.self) { d in
                  Button(L("≥ \(d) 天", "\(d)+ days")) { w.staleDays = d }
                }
              }.fixedSize().disabled(w.scanning)
              Menu(L("最小体积：≥ \(w.staleMinMB) MB", "Min size: \(w.staleMinMB)+ MB")) {
                ForEach([10, 50, 100, 500], id: \.self) { mb in
                  Button(L("≥ \(mb) MB", "\(mb)+ MB")) { w.staleMinMB = mb }
                }
              }.fixedSize().disabled(w.scanning)
            }
          }
          if w.scanning {
            HStack(spacing: 8) {
              ProgressView().controlSize(.small)
              Text(L("正在本机高速扫描…", "Scanning locally…")).font(.callout).foregroundStyle(vis.color)
            }
          } else {
            HStack(spacing: 10) {
              Button {
                w.search()
              } label: {
                Label(
                  w.folders.isEmpty
                    ? L("立即全盘扫描", "Scan full disk")
                    : L("扫描所选范围", "Scan scope"),
                  systemImage: "sparkle.magnifyingglass")
              }
              .buttonStyle(.borderedProminent).tint(vis.color).controlSize(.large)
              Button {
                let p = NSOpenPanel()
                p.canChooseDirectories = true
                p.canChooseFiles = false
                p.allowsMultipleSelection = true
                if p.runModal() == .OK {
                  resetScope(p.urls.map(\.path))
                }
              } label: {
                Label(L("指定目录…", "Pick folder…"), systemImage: "folder.badge.plus")
              }.controlSize(.large)
            }
          }
          Text(
            L("默认跳过系统与云盘目录，只读扫描不会自动删除任何文件", "Skips system & cloud folders. Read-only until you confirm.")
          ).font(.caption2).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        let base = baseRows
        let dupGuides = guidanceMap(for: base)
        let results = FileFilter.apply(
          rows: base,
          onlySelected: w.onlySelected,
          selectedPaths: w.selectedPaths,
          tierFilter: w.cacheTierFilter,
          categoryFilter: w.categoryFilter,
          extFilter: w.extFilter,
          aiVerdicts: w.aiVerdicts,
          dupGuides: dupGuides)
        let selectedInBase = base.filter { w.selectedPaths.contains($0.path) }.count
        let safeCount = base.filter {
          FileFilter.effectiveTier(for: $0, aiVerdicts: w.aiVerdicts, dupGuides: dupGuides) == "safe"
        }.count
        let cautionCount = base.filter {
          FileFilter.effectiveTier(for: $0, aiVerdicts: w.aiVerdicts, dupGuides: dupGuides) == "caution"
        }.count
        let keepCount = base.filter {
          FileFilter.effectiveTier(for: $0, aiVerdicts: w.aiVerdicts, dupGuides: dupGuides) == "keep"
        }.count
        let safeBytes = base.filter {
          FileFilter.effectiveTier(for: $0, aiVerdicts: w.aiVerdicts, dupGuides: dupGuides) == "safe"
        }.reduce(Int64(0)) { $0 + max(0, $1.size) }
        let cautionBytes = base.filter {
          FileFilter.effectiveTier(for: $0, aiVerdicts: w.aiVerdicts, dupGuides: dupGuides) == "caution"
        }.reduce(Int64(0)) { $0 + max(0, $1.size) }
        let keepBytes = base.filter {
          FileFilter.effectiveTier(for: $0, aiVerdicts: w.aiVerdicts, dupGuides: dupGuides) == "keep"
        }.reduce(Int64(0)) { $0 + max(0, $1.size) }
        let maxFileSize = results.map(\.size).max() ?? 0
        let catCounts = Dictionary(grouping: base, by: { FileFilter.category(for: $0) }).mapValues(\.count)
        let extCounts = Dictionary(
          grouping: base, by: { FileFilter.normalizedExtension(for: $0.path) }
        ).mapValues(\.count)
        let extraExts = extCounts.keys
          .filter { $0 != "<none>" && !FileFilter.commonExtensions.contains($0) }
          .sorted { (extCounts[$0] ?? 0) == (extCounts[$1] ?? 0) ? $0 < $1 : (extCounts[$0] ?? 0) > (extCounts[$1] ?? 0) }
          .prefix(10)

        // 统一紧凑筛选条（整合模式专属参数，窄屏横向滚动不裁剪）
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 6) {
            Button {
              w.onlySelected.toggle()
            } label: {
              Label(
                L("已选 (\(selectedInBase))", "Selected (\(selectedInBase))"),
                systemImage: w.onlySelected ? "checkmark.circle.fill" : "checkmark.circle"
              )
              .font(.caption.weight(w.onlySelected ? .semibold : .regular))
              .padding(.horizontal, 10).padding(.vertical, 4)
              .foregroundStyle(w.onlySelected ? .white : (selectedInBase > 0 ? sea : .secondary))
              .background(
                w.onlySelected ? sea : (selectedInBase > 0 ? sea.opacity(0.11) : Color.secondary.opacity(0.09)),
                in: Capsule())
            }.buttonStyle(.plain)

            if w.mode == 6 || w.mode == 8 || canReviewGroup || !w.aiVerdicts.isEmpty {
              let tierLabel: String = {
                switch w.cacheTierFilter {
                case "safe": return L("建议：可清·可删", "Tier: Safe")
                case "caution": return L("建议：需复核", "Tier: Caution")
                case "keep": return L("建议：保留", "Tier: Keep")
                default: return L("建议：全部", "Tier: All")
                }
              }()
              Menu(tierLabel) {
                ForEach(
                  [
                    ("all", L("全部 (\(base.count))", "All (\(base.count))")),
                    ("safe", L("建议可清 / 可删 (\(safeCount))", "Safe / Delete (\(safeCount))")),
                    ("caution", L("按需清理 / 需复核 (\(cautionCount))", "Caution / Review (\(cautionCount))")),
                    ("keep", L("建议保留 (\(keepCount))", "Keep (\(keepCount))")),
                  ],
                  id: \.0
                ) { key, title in
                  Button {
                    w.cacheTierFilter = key
                  } label: {
                    if w.cacheTierFilter == key {
                      Label(title, systemImage: "checkmark")
                    } else {
                      Text(title)
                    }
                  }
                }
              }.controlSize(.small).fixedSize()
            }

            let activeCatLabel = FileCategory(rawValue: w.categoryFilter)?.label ?? FileCategory.all.label
            Menu(L("类别：", "Type: ") + (w.categoryFilter == "all" ? L("全部", "All") : activeCatLabel)) {
              Button {
                w.categoryFilter = "all"
              } label: {
                if w.categoryFilter == "all" {
                  Label(L("全部类别 (\(base.count))", "All types (\(base.count))"), systemImage: "checkmark")
                } else {
                  Text(L("全部类别 (\(base.count))", "All types (\(base.count))"))
                }
              }
              Divider()
              ForEach(FileCategory.allCases.filter { $0 != .all }, id: \.self) { cat in
                let n = catCounts[cat] ?? 0
                Button {
                  w.categoryFilter = cat.rawValue
                } label: {
                  let title = "\(cat.label) (\(n))"
                  if w.categoryFilter == cat.rawValue {
                    Label(title, systemImage: "checkmark")
                  } else {
                    Text(title)
                  }
                }
              }
            }.controlSize(.small).fixedSize()

            let activeExtLabel: String = {
              if w.extFilter.isEmpty { return L("后缀：全部", "Ext: All") }
              if w.extFilter == "<none>" { return L("后缀：无后缀", "Ext: None") }
              return L("后缀：", "Ext: ") + ".\(w.extFilter)"
            }()
            Menu(activeExtLabel) {
              Button {
                w.extFilter = ""
              } label: {
                if w.extFilter.isEmpty {
                  Label(L("全部后缀 (\(base.count))", "All extensions (\(base.count))"), systemImage: "checkmark")
                } else {
                  Text(L("全部后缀 (\(base.count))", "All extensions (\(base.count))"))
                }
              }
              Divider()
              Section(L("常用后缀", "Common extensions")) {
                ForEach(FileFilter.commonExtensions, id: \.self) { ext in
                  let n = extCounts[ext] ?? 0
                  Button {
                    w.extFilter = ext
                  } label: {
                    let title = ".\(ext) (\(n))"
                    if w.extFilter == ext {
                      Label(title, systemImage: "checkmark")
                    } else {
                      Text(title)
                    }
                  }
                }
              }
              if !extraExts.isEmpty {
                Divider()
                Section(L("当前结果其他后缀", "Other in results")) {
                  ForEach(Array(extraExts), id: \.self) { ext in
                    let n = extCounts[ext] ?? 0
                    Button {
                      w.extFilter = ext
                    } label: {
                      let title = ".\(ext) (\(n))"
                      if w.extFilter == ext {
                        Label(title, systemImage: "checkmark")
                      } else {
                        Text(title)
                      }
                    }
                  }
                }
              }
              if (extCounts["<none>"] ?? 0) > 0 {
                Divider()
                Button {
                  w.extFilter = "<none>"
                } label: {
                  let title = L("无后缀 / 目录 (\(extCounts["<none>"] ?? 0))", "No ext / Folder (\(extCounts["<none>"] ?? 0))")
                  if w.extFilter == "<none>" {
                    Label(title, systemImage: "checkmark")
                  } else {
                    Text(title)
                  }
                }
              }
            }.controlSize(.small).fixedSize()

            if w.mode == 8 {
              Menu(L("≥ \(w.staleDays) 天", "\(w.staleDays)+ d")) {
                ForEach([7, 14, 30, 45, 60, 90], id: \.self) { d in
                  Button {
                    w.staleDays = d
                    w.search()
                  } label: {
                    if w.staleDays == d {
                      Label(L("≥ \(d) 天", "\(d)+ days"), systemImage: "checkmark")
                    } else {
                      Text(L("≥ \(d) 天", "\(d)+ days"))
                    }
                  }
                }
              }.controlSize(.small).fixedSize().disabled(w.scanning)
              Menu(L("≥ \(w.staleMinMB) MB", "\(w.staleMinMB)+ MB")) {
                ForEach([10, 50, 100, 500], id: \.self) { mb in
                  Button {
                    w.staleMinMB = mb
                    w.search()
                  } label: {
                    if w.staleMinMB == mb {
                      Label(L("≥ \(mb) MB", "\(mb)+ MB"), systemImage: "checkmark")
                    } else {
                      Text(L("≥ \(mb) MB", "\(mb)+ MB"))
                    }
                  }
                }
              }.controlSize(.small).fixedSize().disabled(w.scanning)
            } else if w.mode == 1 || w.mode == 7 {
              Button(L("智能查找…", "Find AI…")) {
                search = CopyReview.Search(rows: visibleRows, enabled: w.enabled, tasks: w.tasks)
              }.controlSize(.small).fixedSize().disabled(w.scanning || visibleRows.count < 2)
              Picker(L("写入", "Writes"), selection: $w.writer) {
                Text(L("全部组", "All")).tag("")
                ForEach(w.enabled, id: \.self) { name in Text(name).tag(name) }
              }.controlSize(.small).fixedSize().onChange(of: w.enabled) { _, names in
                if !names.contains(w.writer) { w.writer = "" }
              }
            }

            if w.hasActiveFilters {
              Button(L("重置", "Reset")) {
                w.resetFilters()
              }.controlSize(.small).fixedSize()
            }

            if (w.mode == 6 || w.mode == 8) && safeCount > 0 {
              Text(L("可清 \(bytes(safeBytes))", "Safe \(bytes(safeBytes))"))
                .font(.caption.weight(.medium)).foregroundStyle(sea).monospacedDigit().fixedSize()
            }
            Text(L("\(results.count) / \(base.count)", "\(results.count) / \(base.count)"))
              .font(.caption).foregroundStyle(.secondary).monospacedDigit().fixedSize()
          }
        }

        let selected = results.filter { w.selectedPaths.contains($0.path) }
        let selectedBytes = selected.reduce(Int64(0)) { $0 + max(0, $1.size) }
        let allSelected = !results.isEmpty && selected.count == results.count
        if !results.isEmpty {
          HStack(spacing: 8) {
            Button(allSelected ? L("取消全选", "Clear") : L("全选 (\(results.count))", "Select all (\(results.count))")) {
              if allSelected {
                w.selectedPaths.subtract(results.map(\.path))
              } else {
                w.selectedPaths.formUnion(results.map(\.path))
              }
            }.controlSize(.small)
            if w.mode == 6 || w.mode == 8 {
              Button(L("选「建议可清」", "Select Safe")) {
                let safePaths = results.filter { ($0.tier ?? "") == "safe" }.map(\.path)
                w.selectedPaths = Set(safePaths)
              }.controlSize(.small)
            } else if canReviewGroup {
              Button(L("选「建议可删」", "Select Redundant")) {
                let recPaths = results.filter {
                  dupGuides[$0.path]?.tier == .safe && dupGuides[$0.path]?.isKeeper == false
                }.map(\.path)
                w.selectedPaths = Set(recPaths)
              }.controlSize(.small)
            }
            if results.contains(where: { w.aiVerdicts[$0.path]?.action == .delete }) {
              Button(L("选「AI 建议可删」", "Select AI Deletable")) {
                let candidates = results.filter { w.aiVerdicts[$0.path]?.action == .delete }
                w.selectedPaths = safeDeletableSelection(from: candidates)
              }.controlSize(.small).tint(sea)
            }
            if !selected.isEmpty {
              Text(
                L("已选 \(selected.count) 项 · \(bytes(selectedBytes))", "\(selected.count) selected · \(bytes(selectedBytes))")
              ).font(.caption.weight(.medium)).foregroundStyle(sea).monospacedDigit()
            }
            Spacer()
            Button {
              let batch = selected.isEmpty ? Array(results.prefix(20)) : Array(selected.prefix(30))
              judgeRequest = BatchJudgeRequest(
                mode: w.mode,
                modeLabel: labels[w.mode] ?? "",
                rows: batch,
                enabledAgents: w.enabled)
            } label: {
              Label(
                selected.isEmpty
                  ? L("交给 Agent 判断…", "Ask Agent…")
                  : L("交给 Agent 判断 (\(min(selected.count, 30)))…", "Ask Agent (\(min(selected.count, 30)))…"),
                systemImage: "sparkles")
            }.controlSize(.small).buttonStyle(.borderedProminent).tint(sea)
            if canReviewGroup {
              Button(L("复核所选…", "Review…")) {
                if let first = selected.first(where: { $0.group > 0 }) {
                  review = CopyReview(
                    rows: w.rows.filter { $0.group == first.group }, enabled: w.enabled,
                    tasks: w.tasks, exactBytes: w.mode == 1)
                }
              }.controlSize(.small).disabled(selected.isEmpty || !selected.contains { $0.group > 0 })
            }
            Button(L("移入废纸篓…", "Trash…")) {
              batchTrashItems(selected)
            }.controlSize(.small).disabled(selected.isEmpty)
            Button {
              FinderActions.copy(selected.map(\.path).joined(separator: "\n"))
            } label: {
              Image(systemName: "doc.on.doc")
            }.controlSize(.small).disabled(selected.isEmpty)
              .help(L("复制所选路径", "Copy selected paths"))
            Button {
              FinderActions.revealAll(selected.map(\.path))
            } label: {
              Image(systemName: "folder")
            }.controlSize(.small).disabled(selected.isEmpty)
              .help(L("在访达中显示所选项目", "Reveal selected in Finder"))
          }
          .padding(.horizontal, 8).padding(.vertical, 4)
          .background(.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
        }
        if results.isEmpty {
          HStack(spacing: 10) {
            Text(
              L(
                "当前筛选条件下暂无匹配文件（共隐藏 \(w.rows.count) 项）。",
                "No items match active filters (\(w.rows.count) hidden).")
            ).foregroundStyle(.secondary)
            Button(L("清除全部筛选", "Clear filters")) {
              w.resetFilters()
              w.writer = ""
            }.controlSize(.small)
          }.padding(.vertical, 8)
        }
        ScrollView {
          LazyVStack(spacing: 6) {
            // 将扫描摘要与空间占比彩条放入滚动区顶部：首屏可见，往下滚动立即让出全部视口
            VStack(alignment: .leading, spacing: 6) {
              Text(w.info).font(.caption).foregroundStyle(.secondary)
              if safeBytes > 0 || cautionBytes > 0 || keepBytes > 0 {
                HStack(spacing: 12) {
                  ProportionalBar(
                    segments: [
                      BarSegment(id: "safe", label: L("可清/可删", "Safe"), value: safeBytes, color: sea),
                      BarSegment(id: "caution", label: L("需复核", "Review"), value: cautionBytes, color: .orange),
                      BarSegment(id: "keep", label: L("建议保留", "Keep"), value: keepBytes, color: .blue),
                    ],
                    barHeight: 7,
                    showLegend: true)
                  if safeBytes > 0 {
                    HStack(spacing: 4) {
                      Text(L("可释放约", "Reclaimable")).font(.caption2).foregroundStyle(.secondary)
                      Text(bytes(safeBytes))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(sea).monospacedDigit()
                    }.fixedSize()
                  }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
              }
            }
            ForEach(results) { r in
              let cacheGuide = (w.mode == 6 || w.mode == 8) ? DeletionAdvice.forResultFile(r) : nil
              let dupGuide = canReviewGroup && r.group > 0 ? dupGuides[r.path] : nil
              let aiGuide = w.aiVerdicts[r.path]
              let isSelected = w.selectedPaths.contains(r.path)
              HStack(spacing: 10) {
                Toggle(
                  "",
                  isOn: Binding(
                    get: { isSelected },
                    set: { on in
                      if on { w.selectedPaths.insert(r.path) } else { w.selectedPaths.remove(r.path) }
                    })
                ).toggleStyle(.checkbox).labelsHidden()
                  .accessibilityLabel(L("选择", "Select") + " " + URL(fileURLWithPath: r.path).lastPathComponent)
                if r.group > 0 { Badge(text: "#\(r.group)", color: sea) }
                if w.mode == 2 || w.mode == 4 {
                  SweepThumb(path: r.path)
                } else {
                  FileTypeIcon(path: r.path, detail: r.detail, size: 28)
                }
                VStack(alignment: .leading, spacing: 2) {
                  HStack(spacing: 6) {
                    Text(URL(fileURLWithPath: r.path).lastPathComponent)
                      .font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                      .truncationMode(.middle)
                    if let ai = aiGuide {
                      Badge(text: "\(ai.agent) · \(ai.action.label)", color: ai.action.color)
                    } else if let g = cacheGuide {
                      Badge(text: g.tier.label, color: g.tier.color)
                        .help(L("本地规则初筛，可点「交给 Agent 判断…」调用大模型深度分析", "Local rule hint. Use Ask Agent for deep review."))
                    } else if let dg = dupGuide {
                      Badge(text: dg.badge, color: dg.tier.color)
                        .help(L("本地规则初筛，可点「交给 Agent 判断…」调用大模型深度分析", "Local rule hint. Use Ask Agent for deep review."))
                    }
                  }
                  if let ai = aiGuide {
                    HStack(spacing: 4) {
                      Image(systemName: "sparkles").font(.caption2).foregroundStyle(ai.action.color)
                      Text(ai.reason).font(.caption).foregroundStyle(ai.action.color)
                        .lineLimit(1).truncationMode(.tail).help(ai.reason)
                    }
                  } else if let g = cacheGuide, !g.reason.isEmpty {
                    Text(g.reason).font(.caption).foregroundStyle(.secondary)
                      .lineLimit(1).truncationMode(.tail).help(g.reason)
                  } else if let dg = dupGuide {
                    Text(dg.reason).font(.caption).foregroundStyle(.secondary)
                      .lineLimit(1).truncationMode(.tail).help(dg.reason)
                  }
                  Text(r.path).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    .truncationMode(.middle).help(r.path)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                  Text(bytes(r.size)).font(.callout.weight(.medium)).monospacedDigit()
                  if maxFileSize > 0 {
                    MiniUsageBar(
                      value: r.size, maxValue: maxFileSize,
                      color: aiGuide?.action.color ?? cacheGuide?.tier.color ?? dupGuide?.tier.color ?? sea,
                      height: 4)
                    .frame(width: 68)
                  }
                  Text(
                    Double(r.detail).map { dateLabel(Date(timeIntervalSince1970: $0)) } ?? r.detail
                  ).font(.caption2).foregroundStyle(.secondary)
                }
                if canReviewGroup && r.group > 0 {
                  Button(L("复核…", "Review…")) {
                    let isExact = w.mode == 1
                    review = CopyReview(
                      rows: w.rows.filter { $0.group == r.group }, enabled: w.enabled,
                      tasks: w.tasks, exactBytes: isExact)
                    if review == nil {
                      w.info = L("分组不完整，请缩小范围重新扫描。", "Incomplete group. Narrow the search.")
                    }
                  }.controlSize(.small)
                }
                if !canReviewGroup {
                  Button(L("移入废纸篓…", "Trash…")) { trashItem(r) }.controlSize(.small)
                }
                Button {
                  FinderActions.copy(r.path)
                } label: {
                  Image(systemName: "doc.on.doc")
                }.controlSize(.small).help(L("复制路径", "Copy path"))
                Button {
                  FinderActions.open(r.path, fileAllowed: true)
                } label: {
                  Image(systemName: "folder")
                }.controlSize(.small).help(L("在访达中显示", "Reveal in Finder"))
              }.padding(.horizontal, 10).padding(.vertical, 7).background(
                (isSelected ? sea.opacity(0.11) : Color.secondary.opacity(0.07)),
                in: RoundedRectangle(cornerRadius: 9))
            }
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    }
    .padding(.horizontal, 16).padding(.vertical, 12)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .sheet(item: $search) { candidates in
      CopySearchView(search: candidates) { number in
        search = nil
        review = CopyReview(
          rows: w.rows.filter { $0.group == number }, enabled: w.enabled,
          tasks: w.tasks, exactBytes: w.mode == 1)
      }
    }
    .sheet(item: $judgeRequest) { req in
      AgentJudgeView(request: req) { newVerdicts, selectDeletable in
        for (k, v) in newVerdicts { w.aiVerdicts[k] = v }
        if selectDeletable {
          let deleteRows = req.rows.filter { newVerdicts[$0.path]?.action == .delete }
          w.selectedPaths = safeDeletableSelection(from: deleteRows)
        }
        w.saveCurrentMode()
        let agentName = newVerdicts.values.first?.agent ?? "Agent"
        w.info = L(
          "已应用 \(agentName) 的深度判断（\(newVerdicts.count) 项）。",
          "Applied \(agentName) review (\(newVerdicts.count) items).")
      }
    }
    .sheet(item: $review) { group in
      CopyReviewView(group: group) { moved, skipped in
        let remaining = w.rows.filter { !moved.contains($0.path) }
        let counts = Dictionary(grouping: remaining, by: \.group).mapValues(\.count)
        w.rows = remaining.filter { counts[$0.group, default: 0] > 1 }
        w.saveCurrentMode()
        w.info = L(
          "已移入废纸篓 \(moved.count) 份 · 跳过 \(skipped) 份。可从废纸篓放回。",
          "Moved \(moved.count) to Trash · skipped \(skipped). Restore from Trash.")
        if skipped > 0 {
          w.info += L(" 文件已变化、受保护或无法移动，请重新扫描。", " Changed, protected or unavailable. Scan again.")
        }
      }
    }
  }
}
