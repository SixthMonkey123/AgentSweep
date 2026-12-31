import AppKit
import SwiftUI

enum FinderActions {
  static func open(_ path: String, fileAllowed: Bool = false) {
    var directory: ObjCBool = false
    guard fm.fileExists(atPath: path, isDirectory: &directory), directory.boolValue || fileAllowed
    else {
      ask(
        L("找不到此位置", "Location unavailable"),
        L(
          "目录可能已被清理或暂时无法访问。请刷新列表。\n", "This folder may be gone or inaccessible. Refresh the list.\n"
        ) + path)
      return
    }
    let target = URL(fileURLWithPath: path, isDirectory: directory.boolValue)
    if !directory.boolValue || NSWorkspace.shared.isFilePackage(atPath: path) {
      NSWorkspace.shared.activateFileViewerSelecting([target])
    } else if !NSWorkspace.shared.open(target) {
      ask(
        L("无法打开文件夹", "Cannot open folder"), L("请检查访达访问权限。\n", "Check Finder permissions.\n") + path)
    }
  }
  static func copy(_ path: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(path, forType: .string)
  }
  static func revealAll(_ paths: [String]) {
    let urls = paths.filter { fm.fileExists(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    guard !urls.isEmpty else {
      ask(
        L("找不到此位置", "Location unavailable"),
        L("所选项目可能已被清理或无法访问。请刷新列表。", "Selected items may be gone or inaccessible. Refresh."))
      return
    }
    NSWorkspace.shared.activateFileViewerSelecting(urls)
  }
}

enum AdviceTier: String, CaseIterable {
  case safe, caution, keep
  var label: String {
    switch self {
    case .safe: return L("建议可清", "Safe to clean")
    case .caution: return L("按需清理", "Clean if idle")
    case .keep: return L("建议保留", "Keep")
    }
  }
  var color: Color {
    switch self {
    case .safe: return sea
    case .caution: return .orange
    case .keep: return .blue
    }
  }
}

struct DeletionAdvice {
  let tier: AdviceTier
  let reason: String

  static func forRoot(_ root: Root) -> DeletionAdvice {
    if root.appStorage {
      return DeletionAdvice(tier: .keep, reason: L(
        "仅统计大小，不清理应用数据、聊天记录或离线文件。",
        "Watch only. App data, messages and offline files are excluded from cleanup."))
    }
    let last = url(root.path).lastPathComponent
    if root.path.hasSuffix("/.ollama/models") || root.path.contains("/.ollama/models/") {
      return DeletionAdvice(tier: .caution, reason: L(
        "本地大模型权重（可随时重新下载）；停用 Ollama 后请先从菜单栏退出 Ollama，再点「深度清理」安全移入废纸篓",
        "Local model weights (re-downloadable). Quit Ollama from the menu bar, then recycle via Deep review."))
    }
    if root.path.hasSuffix("/.ollama") {
      return DeletionAdvice(tier: .caution, reason: L(
        "含本地大模型权重（~/.ollama/models），停用 Ollama 后请在「深度清理」中勾选清理（勿整目录删配置）",
        "Contains local model weights (~/.ollama/models). Remove blobs via Deep review after quitting Ollama."))
    }
    if root.browserCache {
      if last == "CacheStorage" {
        return DeletionAdvice(tier: .caution, reason: L(
          "可能包含网页离线资源，删除后可能无法离线访问。仅统计，不参与清理。",
          "May contain offline web resources. Monitor only, excluded from cleanup."))
      }
      return DeletionAdvice(tier: .safe, reason: L(
        "可重建的网页、代码或图形缓存。仅统计，不参与清理。",
        "Rebuildable web, code or graphics cache. Monitor only, excluded from cleanup."))
    }
    if last == "projects" {
      return DeletionAdvice(
        tier: .keep,
        reason: L(
          "存放历史对话逐字记录（非长期记忆）。切勿整目录删！需瘦身请点进只删旧日期子目录",
          "Chat transcripts (not long-term memory). Open folder and remove only old subdirs."))
    }
    if last == "workspace" {
      return DeletionAdvice(
        tier: .caution,
        reason: L(
          "含改稿撤销快照（modify_backup_v2）。切勿删外层目录，复核 modify_backup_v2，删除会丢失回退版本",
          "Contains undo snapshots (modify_backup_v2). Keep parent; review modify_backup_v2 before losing undo history."))
    }
    if last == "WorkBuddy" || last == "WorkBuddy AI" {
      return DeletionAdvice(
        tier: .caution,
        reason: L(
          "含活跃任务成果、脚本与舆情配置。切勿整目录删！请点进只删废弃旧日期目录或浏览器 Cache",
          "Contains active task outputs & profiles. Open folder and remove only obsolete subdirs."))
    }
    if last == "editor-sdk-backup" || last == "modify_backup_v2" || last == "CacheStorage" {
      return DeletionAdvice(tier: .caution, reason: L(
        "可能丢失回退版本或网页离线资源，需人工复核",
        "Review manually. Undo history or offline resources may be lost."))
    }
    if ["sessions", "archived_sessions", "brain", "sidecar_data"].contains(last) {
      return DeletionAdvice(
        tier: .keep,
        reason: L(
          "含历史会话或上下文产物，删后将失去对应过程记录（长期记忆仍保留），请打开核对",
          "Contains session history or context; open and inspect before deleting."))
    }
    if root.kind == .slides || root.kind == .snapshots {
      return DeletionAdvice(
        tier: .caution,
        reason: L(
          "PPT 编辑素材或历史快照，确认文稿已保存导出后再按需清理",
          "Slide assets or snapshots; clean only after saving your presentation."))
    }
    let safeNames: Set<String> = [
      "cache", "logs", "log", "editor-sdk-static-cache", "gecko_cache", "ClipboardTemp",
      "browser_evidence", "browser_sandbox", ".system_generated", ".vite", ".nuxt", ".turbo",
      ".parcel-cache", "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache",
      "DerivedData", ".cache",
    ]
    if root.kind == .cache || root.kind == .logs || safeNames.contains(last)
      || root.path.contains("/Library/Caches/") || root.path.hasSuffix(".ShipIt")
      || root.path.hasSuffix("node_modules/.cache") || root.path.hasSuffix(".next/cache")
    {
      return DeletionAdvice(
        tier: .safe,
        reason: L(
          "运行/编译缓存或旧日志，删除后自动重建，不影响源码与正式文件",
          "Regenerated automatically; safe to clean without affecting documents."))
    }
    if ["WorkBuddy", "WorkBuddy AI", "workspace", "projects"].contains(last) {
      return DeletionAdvice(
        tier: .caution,
        reason: L(
          "历史工作区或过程目录，确认旧任务已完成且重要成果已导出后再清理",
          "Historical workspace or project artifacts; clean after confirming work is saved."))
    }
    let cautionNames: Set<String> = [
      ".build", "target", "tmp", ".tmp", "scratch", "worktrees",
      "editor-sdk-backup", "knowledge-upload-tmp", "update_download",
    ]
    if cautionNames.contains(last) || root.path.contains("-updater") {
      return DeletionAdvice(
        tier: .caution,
        reason: L(
          "构建产物、更新包或过程草稿，确认当前任务已完成后可清理（下次构建会重编）",
          "Build artifacts, installers or temp drafts; clean when current work is done."))
    }
    return DeletionAdvice(
      tier: .keep,
      reason: L(
        "包含历史会话、上下文记录或自选目录，不确定时建议保留并先打开核对",
        "Contains session history, context or custom files; inspect before deleting."))
  }

  static func forResultFile(_ row: ResultFile) -> DeletionAdvice? {
    guard let t = row.tier, let tier = AdviceTier(rawValue: t) else { return nil }
    return DeletionAdvice(tier: tier, reason: row.advice ?? "")
  }
}

struct FolderRow: View {
  let row: Row
  var staleDays: Int = 45
  var maxRowSize: Int64 = 0
  @State private var hover = false
  var body: some View {
    let guide = DeletionAdvice.forRoot(row.root)
    Button {
      FinderActions.open(row.id)
    } label: {
      HStack(spacing: 10) {
        ZStack {
          RoundedRectangle(cornerRadius: 8)
            .fill(guide.tier.color.opacity(hover ? 0.22 : 0.13))
            .frame(width: 34, height: 34)
          Image(systemName: hover ? "folder.fill" : "folder")
            .foregroundStyle(guide.tier.color)
            .font(.system(size: 15, weight: .semibold))
        }
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 6) {
            Text(row.root.title).fontWeight(.medium).lineLimit(1)
            Badge(text: guide.tier.label, color: guide.tier.color)
          }
          if row.root.appStorage && !row.root.cacheTree {
            Text(L("缓存 \(bytes(row.cacheSize)) · 其他数据 \(bytes(row.size - row.cacheSize)) · 仅监控",
                   "Cache \(bytes(row.cacheSize)) · Other data \(bytes(row.size - row.cacheSize)) · Watch only"))
              .font(.caption).foregroundStyle(.secondary).lineLimit(1).help(guide.reason)
          }
          if !row.root.appStorage || row.root.cacheTree {
            Text(guide.reason).font(.caption).foregroundStyle(.secondary)
              .lineLimit(1).truncationMode(.tail).help(guide.reason)
          }
          HStack(spacing: 8) {
            if row.staleSize >= 100_000_000 {
              Text(
                L("长期未用 ", "Untouched ") + bytes(row.staleSize)
                  + L(" · \(staleDays)+ 天", " · \(staleDays)+d")
              ).font(.caption2).foregroundStyle(.orange)
            }
            if row.repeatBytes > 0 {
              Text(
                L("疑似重复 ", "Dup ~") + bytes(row.repeatBytes)
              ).font(.caption2).foregroundStyle(.orange)
            }
            Text((row.id as NSString).abbreviatingWithTildeInPath)
              .lineLimit(1).truncationMode(.middle).font(.caption2).foregroundStyle(.tertiary)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .trailing, spacing: 4) {
          Text(bytes(row.size)).font(.callout.weight(.medium)).monospacedDigit()
          if maxRowSize > 0 {
            MiniUsageBar(
              value: row.size, maxValue: maxRowSize, color: guide.tier.color, height: 4
            )
            .frame(width: 78)
          }
        }.frame(width: 86, alignment: .trailing)
        if row.incomplete {
          Badge(text: L("部分跳过", "Partial"))
        } else if row.ready > 0 {
          Badge(text: L("可审查", "Review"), color: sea)
        } else {
          Badge(
            text: row.root.kind == .watch
              ? L("仅监控", "Watch only") : row.size == 0 ? L("空", "Empty") : L("保护中", "Protected"))
        }
        Label(L("打开", "Open"), systemImage: "arrow.up.forward").font(
          .caption.weight(.semibold)
        )
        .foregroundStyle(sea).fixedSize().padding(.horizontal, 9).padding(.vertical, 6)
        .background(sea.opacity(hover ? 0.20 : 0.10), in: RoundedRectangle(cornerRadius: 7))
      }
      .padding(.horizontal, 8).padding(.vertical, 10)
      .background(
        hover ? sea.opacity(0.06) : Color.secondary.opacity(0.025),
        in: RoundedRectangle(cornerRadius: 10))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(L("在访达中打开\n", "Open in Finder\n") + row.id)
    .onHover { hover = $0 }
    .contextMenu {
      Button(L("打开文件夹", "Open folder")) { FinderActions.open(row.id) }
      Button(L("在上级目录中显示", "Reveal in parent")) {
        NSWorkspace.shared.activateFileViewerSelecting([url(row.id)])
      }
      Button(L("复制完整路径", "Copy full path")) { FinderActions.copy(row.id) }
    }
  }
}
