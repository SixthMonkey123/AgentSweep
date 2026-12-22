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
}

struct FolderRow: View {
  let row: Row
  @State private var hover = false
  var body: some View {
    Button {
      FinderActions.open(row.id)
    } label: {
      HStack(spacing: 9) {
        Image(systemName: hover ? "folder.fill" : "folder").foregroundStyle(sea).font(.title3)
        VStack(alignment: .leading, spacing: 5) {
          Text(row.root.title).fontWeight(.medium)
          if row.repeatBytes > 0 {
            Text(
              L("疑似重复素材 ", "Possible duplicates ") + bytes(row.repeatBytes)
                + L(" · 按文件名和大小估算", " · by name and size")
            ).font(.caption).foregroundStyle(.orange)
          }
          Text((row.id as NSString).abbreviatingWithTildeInPath)
            .lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
        if row.incomplete {
          Badge(text: L("部分跳过", "Partial"))
        } else if row.ready > 0 {
          Badge(text: L("可审查", "Review"), color: sea)
        } else {
          Badge(
            text: row.root.kind == .watch
              ? L("仅监控", "Watch only") : row.size == 0 ? L("空", "Empty") : L("保护中", "Protected"))
        }
        Text(bytes(row.size)).monospacedDigit().frame(width: 82, alignment: .trailing)
        Label(L("打开文件夹", "Open folder"), systemImage: "arrow.up.forward").font(
          .callout.weight(.medium)
        )
        .foregroundStyle(sea).fixedSize().padding(.horizontal, 9).padding(.vertical, 6)
        .background(sea.opacity(hover ? 0.18 : 0.09), in: RoundedRectangle(cornerRadius: 7))
      }
      .padding(.horizontal, 6).padding(.vertical, 11)
      .background(sea.opacity(hover ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 9))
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
