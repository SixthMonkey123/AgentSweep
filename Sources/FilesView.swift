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
  var labels: [String] {
    chinese
      ? ["名称与路径", "完全重复", "相似图片", "文档版本", "相似视频", "同期文件"]
      : ["Path", "Exact", "Images", "Documents", "Videos", "By time"]
  }
  var tip: String {
    [
      L(
        "按名称或路径检索，多个关键词用空格隔开。结果按修改时间排序。",
        "Search names and paths. Separate terms with spaces. Newest first."),
      L("相同组已核对文件内容。硬链接仅显示一次。", "Byte-verified matches. Hard links count once."),
      L(
        "比较图片指纹和平均颜色。Δ 越小越相近。", "Compares image fingerprints and average color. Lower Δ is closer."),
      L(
        "按名称或文字相似度分组。Δ 是与组内首份相比有差异的幻灯片编号或段落位置，不含图片与排版。",
        "Groups by name or text. Δ lists differing slide IDs or paragraph positions against the first file. Excludes graphics and layout."
      ),
      L(
        "需 FFmpeg。只比较前 60 秒的画面，每秒一帧，不含音频。",
        "Requires FFmpeg. Compares one frame per second for the first minute, without audio."),
      L("按本轮起止时间匹配，可能包含其他任务的文件。", "Matches by time only. Other tasks may be included."),
    ][w.mode]
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(L("文件搜索", "Local files")).font(.title.bold())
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
          }
        }.disabled(w.scanning)
        if !w.folders.isEmpty {
          Menu(L("已选 \(w.folders.count) 个目录", "\(w.folders.count) folders")) {
            ForEach(w.folders, id: \.self) { p in
              Button("− " + p) {
                w.folders.removeAll { $0 == p }
                w.rows = []
                w.info = ""
              }
            }
            Divider()
            Button(L("清空范围", "Clear folders")) {
              w.folders = []
              w.rows = []
              w.info = ""
            }
          }.fixedSize().disabled(w.scanning)
        }
      }
      Picker("", selection: $w.mode) {
        ForEach(0..<(w.since > 0 ? 6 : 5), id: \.self) { i in Text(labels[i]).tag(i) }
      }.pickerStyle(.segmented).labelsHidden().disabled(w.scanning)
        .onChange(of: w.mode) { _, _ in
          if !w.scanning {
            w.rows = []
            w.info = ""
          }
        }
      HStack {
        TextField(L("文件名或路径，留空查全部", "Name or path, empty for all"), text: $w.query).textFieldStyle(
          .roundedBorder
        ).onSubmit { w.search() }.disabled(w.scanning)
        if w.scanning {
          Button(L("停止", "Stop")) { if w.job?.isRunning == true { w.job?.terminate() } }
        } else {
          Button(L("开始查找", "Search")) { w.search() }.buttonStyle(.borderedProminent).disabled(
            w.folders.isEmpty)
        }
      }.controlSize(.large)
      Text(tip).foregroundStyle(.secondary)
      Divider()
      if w.rows.isEmpty {
        ContentUnavailableView(
          w.info.isEmpty ? L("选择目录，开始查找", "Choose folders to search") : w.info,
          systemImage: "doc.text.magnifyingglass",
          description: Text(L("仅在本机按需扫描，不移动或删除文件。", "On-demand, local and read-only."))
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        Text(w.info).font(.callout).foregroundStyle(.secondary)
        ScrollView {
          LazyVStack(spacing: 8) {
            ForEach(w.rows) { r in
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
                  Text(bytes(r.size))
                  Text(
                    Double(r.detail).map { dateLabel(Date(timeIntervalSince1970: $0)) } ?? r.detail
                  ).font(.caption).foregroundStyle(.secondary)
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
        }
      }
    }.padding(24)
  }
}
