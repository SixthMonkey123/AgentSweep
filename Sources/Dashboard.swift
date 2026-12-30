import Charts
import SwiftUI

let sea = Color(red: 0.02, green: 0.57, blue: 0.52)
func deltaLabel(_ n: Int64) -> String { n == 0 ? "—" : (n > 0 ? "+" : "−") + bytes(abs(n)) }
struct Badge: View {
  let text: String
  var color: Color = .secondary
  var body: some View {
    Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(color).padding(
      .horizontal, 8
    ).padding(.vertical, 4).background(color.opacity(0.11), in: Capsule())
  }
}
struct AppGlyph: View {
  let a: Agent
  var body: some View {
    if !a.app.isEmpty && isDir(a.app) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: a.app)).resizable().frame(
        width: 32, height: 32)
    } else {
      Image(systemName: a.id == shared ? "rectangle.on.rectangle.angled" : "folder.fill").font(
        .system(size: 17, weight: .medium)
      ).foregroundStyle(a.id == shared ? .orange : sea).frame(width: 32, height: 32).background(
        .secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
    }
  }
}
struct Sidebar: View {
  @ObservedObject var model: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Image(systemName: "internaldrive.fill").font(.title2).foregroundStyle(sea)
        Text(L("青松坞 PineJetty", "PineJetty")).font(.headline.bold())
          .lineLimit(1).minimumScaleFactor(0.85)
        Spacer()
        if model.editingMonitors {
          Button(L("完成", "Done")) { model.editingMonitors = false }
            .buttonStyle(.plain).font(.callout.bold()).foregroundStyle(sea)
            .fixedSize().frame(height: 22).accessibilityIdentifier("monitors.done")
        } else {
          Button { model.editingMonitors = true } label: {
            Image(systemName: "minus.circle.fill").foregroundStyle(.secondary)
              .frame(width: 22, height: 22).contentShape(Rectangle())
          }.buttonStyle(.plain).disabled(model.prefs.agents.isEmpty)
            .help(L("编辑监控列表", "Edit monitors"))
            .accessibilityLabel(L("编辑监控列表", "Edit monitors"))
            .accessibilityIdentifier("monitors.edit")
          Menu {
            Button(L("添加应用…", "Add app…")) { model.choose(true) }
            Button(L("添加监控目录…", "Watch folder…")) { model.choose(false) }
            if let stopped = model.prefs.stopped, !stopped.isEmpty {
              Divider()
              Menu(L("恢复监控", "Restore monitoring")) {
                ForEach(stopped) { agent in
                  Button(agent.name) { model.add(agent) }
                }
              }
            }
          } label: {
            Image(systemName: "plus")
          }.menuStyle(.borderlessButton).fixedSize().disabled(model.busy)
        }
      }.padding(.horizontal, 10).padding(.vertical, 17)
      HStack {
        Text(model.usage).monospacedDigit()
        Spacer()
        if model.plan?.limit != nil {
          Button(L("升级 Pro", "Upgrade")) { _ = PineRegistration.choose() }
            .buttonStyle(.plain).foregroundStyle(sea)
        }
      }.font(.caption).padding(.horizontal, 14).padding(.bottom, 6)
      Text(L("合计  ", "Total  ") + bytes(model.total)).font(.headline).monospacedDigit().padding(
        .horizontal, 18)
      Text(L("磁盘可用  ", "Free  ") + (model.free < 0 ? "—" : bytes(model.free))).foregroundStyle(
        .secondary
      ).font(.callout).padding(.horizontal, 18).padding(.top, 4)
      Divider().padding(.vertical, 13)
      ScrollView {
        VStack(spacing: 4) {
          ForEach(model.prefs.agents) { a in
            let size = model.data[a.id]?.size ?? 0
            let level = DiskSignal.level(size, model.delta(a.id,24))
            Button {
              if !model.editingMonitors { model.selection = a.id }
            } label: {
              HStack(spacing: 10) {
                AppGlyph(a: a)
                VStack(alignment: .leading, spacing: 5) {
                  Text(model.pauseLabel(a.id) + a.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                  HStack {
                    Text(bytes(size)).font(.caption).monospacedDigit()
                    Spacer()
                    if level > 0 || size >= Int64(a.limit) * GB {
                      Image(systemName: "exclamationmark.circle.fill").foregroundStyle(level == 2 ? Color.red : Color.orange)
                    } else if a.running {
                      Circle().foregroundStyle(sea).frame(width: 6, height: 6)
                    }
                  }.foregroundStyle(.secondary)
                }
              }.padding(.trailing, model.editingMonitors ? 21 : 0).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(
                  model.selection == a.id ? sea.opacity(0.14) : Color.clear,
                  in: RoundedRectangle(cornerRadius: 11)
                ).contentShape(Rectangle())
            }.buttonStyle(.plain)
              .overlay(alignment: .topTrailing) {
                if model.editingMonitors {
                  Button { model.stopMonitor(a.id) } label: {
                    Image(systemName: "xmark.circle.fill")
                      .font(.system(size: 17, weight: .semibold))
                      .symbolRenderingMode(.palette).foregroundStyle(.white, .red)
                      .frame(width: 28, height: 28).contentShape(Rectangle())
                  }
                  .buttonStyle(.plain).disabled(model.cleaningID == a.id)
                  .help(L("停止监控 ", "Stop monitoring ") + a.name)
                  .accessibilityLabel(L("停止监控 ", "Stop monitoring ") + a.name)
                  .accessibilityIdentifier("monitors.stop." + a.id)
                }
              }
              .contextMenu {
                if !model.pauseLabel(a.id).isEmpty {
                  Button(L("优先监控", "Monitor first")) { model.priority(a.id) }.disabled(model.busy)
                }
                Button(L("停止监控", "Stop monitoring")) { model.removeMonitor(a.id) }
                  .disabled(model.busy)
              }
          }
        }.padding(.horizontal, 8)
      }
      if !model.newApps.isEmpty {
        Menu(L("发现新应用  \(model.newApps.count)", "Discovered  \(model.newApps.count)")) {
          ForEach(model.newApps) { a in
            Menu(a.name) {
              Button(L("加入监控", "Monitor")) { model.add(a) }
              Button(L("忽略", "Ignore")) {
                model.prefs.ignored.append(a.id)
                model.newApps.removeAll { $0.id == a.id }
                model.save()
              }
            }
          }
        }.padding(.horizontal, 12).disabled(model.busy)
      }
      Divider().padding(.top, 8)
      HStack {
        Button {
          model.settings = true
        } label: {
          Label(L("设置与记录", "Settings & history"), systemImage: "gearshape")
        }.buttonStyle(.plain)
        Spacer()
        Button {
          model.refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.buttonStyle(.plain).disabled(model.busy).help(L("重新扫描", "Rescan"))
      }.padding(16)
    }.frame(width: 230).background(.regularMaterial)
      .onChange(of: model.prefs.agents.isEmpty) { _, empty in
        if empty { model.editingMonitors = false }
      }
      .onDisappear { model.editingMonitors = false }
  }
}
struct Metric: View {
  var title: String, value: String
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.callout).foregroundStyle(.secondary)
      Text(value).font(.system(size: 23, weight: .semibold, design: .rounded)).lineLimit(1)
        .minimumScaleFactor(0.65).monospacedDigit()
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
struct Dashboard: View {
  @ObservedObject var m: Model
  var onOpenStale: ((Int) -> Void)? = nil
  var body: some View {
    HStack(spacing: 0) {
      Sidebar(model: m)
      Divider()
      if m.prefs.agents.isEmpty {
        ContentUnavailableView(L("暂无监控项目", "No monitors"), systemImage: "internaldrive",
          description: Text(L("点击左上角的 ＋ 添加或恢复监控。", "Use + to add or restore a monitor.")))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        details
      }
    }
    .sheet(isPresented: $m.deepOpen, onDismiss: { m.refresh() }) { DeepReviewSheet(m:m) }
    .sheet(isPresented: $m.settings) { PreferencesView(m: m) }
    .sheet(isPresented: Binding(get: { m.reviewID != nil }, set: { if !$0 { m.reviewID = nil } })) {
      Review(m: m)
    }
  }
  var details: some View {
      VStack(alignment: .leading, spacing: 16) {
        top
        let day = m.delta(m.selection,24)
        let level = DiskSignal.level(m.current.size,day)
        if level > 0 {
          HStack {
            Image(systemName:"exclamationmark.circle.fill")
            Text(level == 2 ? L("重点关注 · 占用 ≥ 5 GB","High usage ≥ 5 GB") :
                 (m.current.size >= 3*GB ? L("占用提醒 ≥ 3 GB","Usage ≥ 3 GB") : L("增长提醒","Growth alert")))
            if day >= 500_000_000 { Text("24h +\(bytes(day))") }
            Spacer()
            Text(L("含受保护数据","Includes protected data"))
          }.font(.callout).foregroundStyle(level == 2 ? Color.red : Color.orange)
        }
        if !m.banner.isEmpty {
          HStack {
            Text(m.banner).font(.callout).lineLimit(3)
            Spacer()
            Button {
              m.banner = ""
            } label: {
              Image(systemName: "xmark")
            }.buttonStyle(.plain)
          }.padding(10).background(sea.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
        }
        summary
        if m.totalStale >= 500_000_000 || m.current.staleSize >= 100_000_000 {
          HStack(spacing: 8) {
            Image(systemName: "clock.badge.exclamationmark").foregroundStyle(.orange)
            Text(
              L("历史长期未打开文件提醒：", "Long-unopened files: ")
                + L(
                  "监控目录共 \(bytes(m.totalStale)) 超过 \(m.prefs.effectiveStaleDays) 天未打开",
                  "\(bytes(m.totalStale)) untouched for \(m.prefs.effectiveStaleDays)+ days")
                + (m.current.staleSize > 0
                  ? L("（当前应用 \(bytes(m.current.staleSize))）", " (\(bytes(m.current.staleSize)) in this app)")
                  : "")
            ).font(.callout).lineLimit(2)
            Spacer()
            if let onOpenStale {
              Button(L("全盘查看长期未用 →", "Inspect stale files →")) {
                onOpenStale(m.prefs.effectiveStaleDays)
              }.buttonStyle(.borderless).foregroundStyle(.orange).fixedSize()
            }
          }
          .padding(.horizontal, 12).padding(.vertical, 9)
          .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
        }
        controls
        rows
        bottom
      }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity).background(
        Color(nsColor: .windowBackgroundColor))
  }
  var top: some View {
    HStack {
      Text(m.active.name).font(.system(size: 23, weight: .bold)).lineLimit(1)
      Badge(
        text: m.active.running ? L("运行中", "Running") : L("未运行", "Idle"),
        color: m.active.running ? sea : .secondary)
      Spacer()
      if m.busy { ProgressView().controlSize(.small) }
      if let d = m.last {
        Text(L("更新于 ", "Updated ") + d.formatted(date: .omitted, time: .standard)).foregroundStyle(
          .secondary
        ).font(.caption)
      }
      Menu {
        Button(L("添加应用…", "Add app…")) { m.choose(true) }
        Button(
          m.selection == shared
            ? L("单独监控目录…", "Watch folder separately…") : L("为此应用添加目录…", "Add folder to app…")
        ) { m.choose(false) }
        Button(L("停止监控", "Stop monitoring")) { m.removeMonitor(m.selection) }
        ForEach(m.active.extra, id: \.self) { p in
          Button((m.isPausedPath(p) ? L("已暂停 · ", "Paused · ") : "") +
                 L("取消监控 ", "Stop watching ") + url(p).lastPathComponent) {
            if UUID(uuidString: m.active.id) != nil && m.active.extra.count == 1 {
              m.stopMonitor(m.selection)
            } else {
              m.change { $0.extra.removeAll { $0 == p } }
            }
            m.refresh()
          }
        }
      } label: {
        Image(systemName: "ellipsis.circle")
      }.menuStyle(.borderlessButton).fixedSize().disabled(m.busy)
    }
  }
  var summary: some View {
    VStack(spacing: 12) {
      HStack {
        Metric(title: L("监控目录占用", "Monitored"), value: bytes(m.current.size))
        Metric(title: L("近 1 小时变化", "1h change"), value: deltaLabel(m.delta(m.selection, 1)))
        Metric(title: L("近 24 小时变化", "24h change"), value: deltaLabel(m.delta(m.selection, 24)))
        Metric(title: L("符合清理规则", "Reviewable"), value: bytes(m.current.ready))
      }
      let points = m.comparableHistory(m.selection)
      if points.count > 1 {
        Chart(points, id: \.date) { p in
          AreaMark(x: .value(L("时间", "Time"), p.date), y: .value("GB", Double(p.size) / 1e9))
            .foregroundStyle(
              .linearGradient(
                colors: [sea.opacity(0.18), sea.opacity(0.01)], startPoint: .top, endPoint: .bottom)
            )
          LineMark(x: .value(L("时间", "Time"), p.date), y: .value("GB", Double(p.size) / 1e9))
            .foregroundStyle(sea)
        }.chartYAxis(.hidden).chartXAxis(.hidden).frame(height: 33).help(
          L("最近 7 天占用变化，从开始监控时记录", "Last seven days, from first scan"))
      } else {
        ProgressView(value: min(Double(m.current.size) / (Double(m.active.limit) * 1e9), 1)).tint(
          sea)
      }
    }.padding(17).background(.background, in: RoundedRectangle(cornerRadius: 14))
  }
  var controls: some View {
    HStack(spacing: 12) {
      Stepper(
        L("提醒值  \(m.active.limit) GB", "Alert  \(m.active.limit) GB"),
        value: Binding(get: { m.active.limit }, set: { n in m.change { $0.limit = n } }),
        in: 1...500
      ).fixedSize()
      Spacer()
      if m.active.builtIn && m.selection != workspaceCacheID {
        Picker(
          L("清理方式", "Cleanup"),
          selection: Binding(
            get: { m.active.mode },
            set: { v in
              if v == 2
                && ask(
                  L("开启自动清理？", "Enable automatic cleanup?"),
                  L(
                    "\(m.active.name) 退出后，闲置超过 24 小时的已知桌面缓存和超过 7 天的普通日志会被移入废纸篓。自选目录和 PPT 不参与。",
                    "After \(m.active.name) quits, known caches idle for 24 hours and logs older than 7 days can move to Trash. Excludes PPT and custom folders."
                  ), [L("开启", "Enable"), L("取消", "Cancel")]) != 0
              {
                return
              }
              m.change { $0.mode = v }
            })
        ) {
          Text(L("手动", "Manual")).tag(0)
          Text(L("退出后询问", "Ask after exit")).tag(1)
          if m.selection != shared { Text(L("自动移入废纸篓", "Auto Trash")).tag(2) }
        }.fixedSize()
      } else {
        Badge(text: L(m.selection == workspaceCacheID ? "工作区过程缓存 · 只读监控" : "自选应用 · 仅监控", "Monitor only"))
      }
    }.disabled(m.busy)
  }

  var rows: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(L("目录明细", "Folders")).font(.headline)
        Spacer()
        Text(L("单击任意一行打开文件夹 · 右键复制路径", "Click to open · Right-click for path")).font(.caption)
          .foregroundStyle(.secondary)
      }
      Divider()
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(m.current.rows.filter { !$0.root.browserCache || $0.size > 0 || $0.incomplete }) { row in
            FolderRow(row: row, staleDays: m.prefs.effectiveStaleDays)
            Divider()
          }
          if m.current.rows.isEmpty {
            Text(
              m.busy
                ? L("正在统计目录…", "Scanning…")
                : L("未发现匹配的缓存，可通过右上角添加目录。", "No known cache folders. Add one from the top menu.")
            ).foregroundStyle(.secondary).padding(.vertical, 30)
          }
        }
      }
    }
  }
  var bottom: some View {
    HStack(spacing: 14) {
      Text(
        m.selection == shared
          ? L(
            "请先退出两个 WorkBuddy。保护近 30 分钟的改动，快照清理需要原稿。",
            "Quit both WorkBuddy apps. Recent changes are protected for 30 minutes. Snapshots need a saved copy."
          )
          : L(
            "提醒值不会阻止应用写入。仅清理已退出应用的已知缓存及旧日志。",
            "Alerts do not cap writes. Only idle caches and old logs qualify after exit.")
      ).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      Spacer()
      Button(L("深度清理", "Deep review")) { m.deepOpen = true }
        .disabled(m.busy || m.reviewID != nil)
      Button(L("审查清理项", "Review items")) { m.reviewID = m.selection }.buttonStyle(
        .borderedProminent
      ).tint(sea).controlSize(.large)
        .disabled(m.busy || m.current.items.isEmpty)
    }
  }
}
