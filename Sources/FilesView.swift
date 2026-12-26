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

  var modeOrder: [Int] {
    var base = [0, 1, 7, 2, 3, 4, 6]
    if w.since > 0 { base.append(5) }
    return base
  }
  var visibleRows: [ResultFile] {
    guard (w.mode == 1 || w.mode == 7), !w.writer.isEmpty else { return w.rows }
    let paths = Set(w.tasks.filter { $0.source == w.writer }.flatMap(\.outputs))
    let groups = Set(w.rows.filter { paths.contains($0.path) }.map(\.group))
    return w.rows.filter { groups.contains($0.group) }
  }
  var labels: [Int: String] {
    chinese
      ? [
        0: "名称路径", 1: "完全重复", 7: "相似重复", 2: "相似图片",
        3: "文档版本", 4: "相似视频", 6: "过程缓存", 5: "同期文件",
      ]
      : [
        0: "Path", 1: "Exact", 7: "Similar", 2: "Images",
        3: "Documents", 4: "Videos", 6: "Process Cache", 5: "By time",
      ]
  }
  var tip: String {
    switch w.mode {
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
    default:
      return L("按本轮起止时间匹配，可能包含其他任务的文件。", "Matches by time only. Other tasks may be included.")
    }
  }
  var canReviewGroup: Bool { w.mode == 1 || w.mode == 7 || w.mode == 3 }

  func trashProcessItem(_ row: ResultFile) {
    let p = row.path
    guard safePath(p) else {
      w.info = L("路径无效或为符号链接，已跳过。", "Invalid path or symlink. Skipped.")
      return
    }
    let choice = ask(
      L("将此过程缓存移入废纸篓？", "Move this process cache to Trash?"),
      "\(p)\n\(bytes(row.size)) · \(row.detail)\n"
        + L("移入废纸篓后可随时放回，清空废纸篓才会释放空间。", "Recoverable from Trash until emptied."),
      [L("移入废纸篓", "Move to Trash"), L("取消", "Cancel")])
    guard choice == 0 else { return }
    do {
      try fm.trashItem(at: url(p), resultingItemURL: nil)
      w.rows.removeAll { $0.path == p }
      w.saveCurrentMode()
      w.info = L("已移入废纸篓：\(url(p).lastPathComponent)", "Moved to Trash: \(url(p).lastPathComponent)")
    } catch {
      w.info = L("移入废纸篓失败：", "Failed to move to Trash: ") + error.localizedDescription
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(L("磁盘管理", "Disk Management")).font(.title.bold())
        Spacer()
        Button(L("添加目录…", "Add folders…")) {
          let p = NSOpenPanel()
          p.canChooseDirectories = true
          p.canChooseFiles = false
          p.allowsMultipleSelection = true
          if p.runModal() == .OK {
            for url in p.urls where !w.folders.contains(url.path) { w.folders.append(url.path) }
            w.rows = []
            w.info = ""
            w.modeCache.removeAll()
          }
        }.disabled(w.scanning)
        if !w.folders.isEmpty {
          Menu(L("已选 \(w.folders.count) 个目录", "\(w.folders.count) folders")) {
            ForEach(w.folders, id: \.self) { p in
              Button("− " + p) {
                w.folders.removeAll { $0 == p }
                w.rows = []
                w.info = ""
                w.modeCache.removeAll()
              }
            }
            Divider()
            Button(L("清空范围", "Clear folders")) {
              w.folders = []
              w.rows = []
              w.info = ""
              w.modeCache.removeAll()
            }
          }.fixedSize().disabled(w.scanning)
        }
      }
      Picker(
        "",
        selection: Binding(
          get: { w.mode },
          set: { w.switchMode($0) })
      ) {
        ForEach(modeOrder, id: \.self) { i in Text(labels[i] ?? "").tag(i) }
      }.pickerStyle(.segmented).labelsHidden().disabled(w.scanning)
      HStack {
        TextField(
          w.mode == 6
            ? L("可选过滤词（如 build / target / tmp），留空扫描全部过程缓存", "Optional filter, empty for all caches")
            : L("文件名或路径，留空查全部", "Name or path, empty for all"),
          text: $w.query
        ).textFieldStyle(.roundedBorder).onSubmit { w.search() }.disabled(w.scanning)
        if w.scanning {
          Button(L("停止", "Stop")) { if w.job?.isRunning == true { w.job?.terminate() } }
        } else {
          Button(L("开始查找", "Search")) { w.search() }.buttonStyle(.borderedProminent).disabled(
            w.folders.isEmpty)
        }
      }.controlSize(.large)
      if w.mode == 1 || w.mode == 7 {
        HStack {
          Text(tip).foregroundStyle(.secondary).lineLimit(2)
          Spacer()
          Button(L("智能查找…", "Find with AI…")) {
            search = CopyReview.Search(rows: visibleRows, enabled: w.enabled, tasks: w.tasks)
          }.disabled(w.scanning || visibleRows.count < 2)
          Picker(L("写入记录", "Writes"), selection: $w.writer) {
            Text(L("全部重复组", "All groups")).tag("")
            ForEach(w.enabled, id: \.self) { name in Text(name).tag(name) }
          }.fixedSize().onChange(of: w.enabled) { _, names in
            if !names.contains(w.writer) { w.writer = "" }
          }
        }
      } else {
        Text(tip).foregroundStyle(.secondary)
      }
      Divider()
      if w.rows.isEmpty {
        ContentUnavailableView(
          w.info.isEmpty ? L("选择目录，开始查找", "Choose folders to search") : w.info,
          systemImage: w.mode == 6 ? "shippingbox" : "doc.text.magnifyingglass",
          description: Text(
            L("扫描只在本机进行，不会自动移动或删除文件。", "Local scan. No automatic moves or deletions."))
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        Text(w.info).font(.callout).foregroundStyle(.secondary)
        let results = visibleRows
        if results.isEmpty {
          Text(L("没有匹配此 Agent 写入记录的重复组。", "No matching recorded writes for this agent."))
        }
        ScrollView {
          LazyVStack(spacing: 8) {
            ForEach(results) { r in
              HStack(spacing: 12) {
                if r.group > 0 { Badge(text: "#\(r.group)", color: sea) }
                if w.mode == 2 || w.mode == 4 { SweepThumb(path: r.path) }
                VStack(alignment: .leading, spacing: 5) {
                  Text(URL(fileURLWithPath: r.path).lastPathComponent).font(.headline).lineLimit(1)
                    .truncationMode(.middle)
                  Text(r.path).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .truncationMode(.middle).help(r.path)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                  Text(bytes(r.size)).monospacedDigit()
                  Text(
                    Double(r.detail).map { dateLabel(Date(timeIntervalSince1970: $0)) } ?? r.detail
                  ).font(.caption).foregroundStyle(.secondary)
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
                  }
                }
                if w.mode == 6 {
                  Button(L("移入废纸篓…", "Trash…")) { trashProcessItem(r) }
                }
                Button {
                  FinderActions.copy(r.path)
                } label: {
                  Image(systemName: "doc.on.doc")
                }.help(L("复制路径", "Copy path"))
                Button {
                  FinderActions.open(r.path, fileAllowed: true)
                } label: {
                  Image(systemName: "folder")
                }.help(L("在访达中显示", "Reveal in Finder"))
              }.padding(12).background(
                .secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
            }
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .sheet(item: $search) { candidates in
      CopySearchView(search: candidates) { number in
        search = nil
        review = CopyReview(
          rows: w.rows.filter { $0.group == number }, enabled: w.enabled,
          tasks: w.tasks, exactBytes: w.mode == 1)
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
