import SwiftUI

struct Review: View {
  @ObservedObject var m: Model
  @State private var picked = Set<String>()
  @State private var permanent = false
  @State private var saved = false
  var selected: [Item] { m.current.items.filter { picked.contains($0.id) } }
  func confirm() {
    let items = selected
    let agent = m.active
    guard !items.isEmpty, !agent.running else { return }
    var savedPath: String?
    if items.contains(where: { $0.kind == .snapshots }) {
      let panel = NSOpenPanel()
      panel.message = L(
        "选择已保存的 PPT 原稿。仅移除与原稿完全相同的快照，其他快照将跳过。",
        "Choose the saved PPTX. Only a byte-identical snapshot can be moved.")
      panel.canChooseDirectories = false
      panel.allowsMultipleSelection = false
      guard panel.runModal() == .OK, let path = panel.url?.path else { return }
      savedPath = path
    }
    let title =
      permanent
      ? L("永久删除所选的 \(items.count) 项？", "Permanently delete \(items.count) items?")
      : L("将所选的 \(items.count) 项移至废纸篓？", "Move \(items.count) selected items to Trash?")
    let note =
      permanent
      ? L("跳过废纸篓，无法撤销。", "Bypasses Trash. This cannot be undone.")
      : L(
        "可从废纸篓恢复。清空废纸篓后才会释放空间。",
        "Recoverable in Trash until emptied. Moving files alone does not free space.")
    if ask(
      title, agent.name + " · " + bytes(items.reduce(0) { $0 + $1.mark.size }) + "\n" + note,
      [
        L("取消", "Cancel"),
        permanent ? L("确认永久删除", "Delete permanently") : L("移入废纸篓", "Move to Trash"),
      ]) == 1
    {
      m.reviewID = nil
      m.perform(agent, items, false, savedPath, permanent: permanent)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(m.active.name + L(" · 清理审查", " · Review")).font(.title2.bold())
      Text(
        m.selection == shared
          ? L(
            "临时素材按会话和素材清单分组，可能涉及多份文稿。快照需与另选的原稿逐字节一致。每次仅选一份快照。",
            "Multiple decks may share assets. Review each group. Select at most one snapshot and supply a byte-identical saved original."
          )
          : L(
            "右侧文件夹可查看原位置，最近修改或仍在被使用的项目会跳过。",
            "Reveal items on the right. Changed or open items are skipped.")
      ).foregroundStyle(.secondary)
      if m.active.running {
        Text(L("应用还在运行。请先保存并完全退出，再重新打开审查。", "Save and quit the app, then reopen this review."))
          .foregroundStyle(.orange)
      }
      HStack {
        if m.selection != shared {
          Button(L("全选", "Select all")) { picked = Set(m.current.items.map(\.id)) }
        }
        Button(L("全不选", "Clear")) { picked = [] }
        Spacer()
        Text(
          L("已选 \(selected.count) 项 · ", "Selected \(selected.count) · ")
            + bytes(selected.reduce(0) { $0 + $1.mark.size })
        ).monospacedDigit()
      }
      List(m.current.items) { item in
        HStack {
          Toggle(
            isOn: Binding(
              get: { picked.contains(item.id) },
              set: { if $0 { picked.insert(item.id) } else { picked.remove(item.id) } })
          ) {
            VStack(alignment: .leading) {
              Text(item.title + " · " + dateLabel(Date(timeIntervalSince1970: item.mark.time)))
              Text(item.path).lineLimit(1).truncationMode(.middle).font(.caption).foregroundStyle(
                .secondary
              ).help(item.path)
            }
          }
          Spacer()
          Text(bytes(item.mark.size)).monospacedDigit()
          Button {
            FinderActions.open(item.path, fileAllowed: true)
          } label: {
            Label(
              isDir(item.path) ? L("打开文件夹", "Open folder") : L("定位文件", "Reveal file"),
              systemImage: "folder")
          }.buttonStyle(.borderless).fixedSize().contextMenu {
            Button(L("复制完整路径", "Copy full path")) { FinderActions.copy(item.path) }
          }
        }.padding(.vertical, 4)
      }
      if m.selection == shared {
        Toggle(
          L(
            "已确认涉及的 PPT 正式稿均已保存，并且不再需要所选版本",
            "I saved every affected deck and no longer need these versions."), isOn: $saved)
      }
      HStack {
        Toggle(L("永久删除，跳过废纸篓", "Delete permanently, bypass Trash"), isOn: $permanent)
          .foregroundStyle(permanent ? Color.red : .secondary)
        Spacer()
        Button(L("取消", "Cancel")) { m.reviewID = nil }.keyboardShortcut(.cancelAction)
        Button(permanent ? L("永久删除…", "Delete permanently…") : L("移入废纸篓…", "Move to Trash…")) {
          confirm()
        }.buttonStyle(.borderedProminent).tint(
          permanent ? .red : sea
        )
        .disabled(
          selected.filter { $0.kind == .snapshots }.count > 1 || selected.isEmpty
            || m.active.running || (m.selection == shared && !saved))
      }
    }.padding(22).frame(width: 730, height: 550)
  }
}

struct PreferencesView: View {
  @ObservedObject var m: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(L("设置与记录", "Settings & history")).font(.title2.bold())
      Form {
        Section(L("后台运行", "Background")) {
          Toggle(
            L("登录 Mac 时启动", "Launch at login"), isOn: Binding(get: { m.login }, set: m.toggleLogin))
          Toggle(L("在日志中记录新发现的 Agent", "Log newly discovered agents"), isOn: $m.prefs.discovery)
          Picker(L("定期检查", "Scan every"), selection: $m.prefs.interval) {
            ForEach([1, 5, 10, 15, 30, 60], id: \.self) { Text(L("\($0) 分钟", "\($0) min")).tag($0) }
          }
        }
        Section(L("磁盘提醒", "Storage alerts")) {
          Text(L("提醒会静默记入右上角的「占用增长日志」。",
                 "Alerts go to the storage log in the upper right.")).foregroundStyle(.secondary)
          Stepper(
            L("监控目录合计超过 \(m.prefs.total) GB", "Total above \(m.prefs.total) GB"),
            value: $m.prefs.total, in: 1...500)
          Stepper(
            L(
              "单个应用每小时增长超过 \(m.prefs.growth) GB",
              "Hourly increase above \(m.prefs.growth) GB per app"), value: $m.prefs.growth,
            in: 1...100)
          Stepper(
            L("可用空间低于 \(m.prefs.low) GB", "Free space below \(m.prefs.low) GB"),
            value: $m.prefs.low, in: 1...500)
          Picker(
            L("长期未打开判定天数", "Unopened file threshold"),
            selection: Binding(
              get: { m.prefs.effectiveStaleDays },
              set: { m.prefs.staleDays = $0 })
          ) {
            ForEach([7, 14, 30, 45, 60, 90], id: \.self) { Text(L("\($0) 天", "\($0) days")).tag($0) }
          }
          Stepper(
            L(
              "长期未打开文件超过 \(m.prefs.effectiveStaleLimitGB) GB 时提醒",
              "Alert when unopened files exceed \(m.prefs.effectiveStaleLimitGB) GB"),
            value: Binding(
              get: { m.prefs.effectiveStaleLimitGB },
              set: { m.prefs.staleLimitGB = $0 }),
            in: 1...200)
        }
        Section(L("恢复文件", "Recovery")) {
          Button(L("在废纸篓中查看最近移入的项目", "Show recent items in Trash")) {
            let files = m.prefs.recentTrash.filter {
              $0.hasPrefix(home + "/.Trash/") && fm.fileExists(atPath: $0)
            }.map(url)
            if files.isEmpty {
              NSWorkspace.shared.open(url(home + "/.Trash"))
            } else {
              NSWorkspace.shared.activateFileViewerSelecting(files)
            }
          }
          Text(
            L("在访达中右键选择「放回」，遇到重名请保留两份。", "Choose Put Back in Finder. Keep both if names collide."))
        }
        Section(L("最近记录", "History")) {
          if m.prefs.log.isEmpty {
            Text(L("尚无提醒和清理操作", "No recent activity")).foregroundStyle(.secondary)
          }
          ForEach(Array(m.prefs.log.enumerated()), id: \.offset) { e in
            Text(e.element).font(.callout)
          }
        }
      }.formStyle(.grouped)
      HStack {
        Button(L("恢复已忽略的发现提示", "Reset ignored apps and alerts")) {
          m.prefs.ignored = []
          m.prefs.snooze = [:]
        }
        Button(L("使用说明", "Guide")) {
          if let u = Bundle.main.url(forResource: chinese ? "zh" : "en", withExtension: "txt") {
            NSWorkspace.shared.open(u)
          }
        }
        Spacer()
        Button(L("完成", "Done")) { m.settings = false }.keyboardShortcut(.defaultAction)
      }
    }.padding(20).frame(width: 560, height: 580).onDisappear {
      m.save()
      m.refresh()
    }
  }
}
