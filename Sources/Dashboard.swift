import Charts
import SwiftUI

let sea = Color(red: 0.13, green: 0.56, blue: 0.45)
func deltaLabel(_ n: Int64) -> String { n == 0 ? "—" : (n > 0 ? "+" : "−") + bytes(abs(n)) }
struct Badge: View {
  let text: String
  var color: Color = .secondary
  var body: some View {
    Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(color).padding(
      .horizontal, 8
    ).padding(.vertical, 3.5).background(color.opacity(0.12), in: Capsule())
  }
}
struct AppGlyph: View {
  let a: Agent
  var body: some View {
    if !a.app.isEmpty && isDir(a.app) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: a.app)).resizable().frame(
        width: 30, height: 30)
    } else {
      Image(systemName: a.id == shared ? "rectangle.on.rectangle.angled" : "shippingbox.fill").font(
        .system(size: 15, weight: .semibold)
      ).foregroundStyle(a.id == shared ? .orange : sea).frame(width: 30, height: 30).background(
        (a.id == shared ? Color.orange : sea).opacity(0.13), in: RoundedRectangle(cornerRadius: 8))
    }
  }
}
struct Sidebar: View {
  @ObservedObject var model: Model
  var body: some View {
    let maxAppSize = model.prefs.agents.map { model.data[$0.id]?.size ?? 0 }.max() ?? 0
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(L("缓存监控", "Storage")).font(.headline.bold())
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
            Image(systemName: "plus.circle.fill").foregroundStyle(sea)
          }.menuStyle(.borderlessButton).fixedSize().disabled(model.busy)
        }
      }.padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 8)
      HStack {
        Text(model.usage).monospacedDigit()
        Spacer()
        if model.plan?.limit != nil {
          Button(L("升级 Pro", "Upgrade")) { _ = PineRegistration.choose() }
            .buttonStyle(.plain).foregroundStyle(sea)
        }
      }.font(.caption).padding(.horizontal, 14).padding(.bottom, 6)
      // DaisyDisk 风格紧凑环形容量仪表卡片
      HStack(spacing: 9) {
        StorageRingGauge(
          monitoredBytes: model.total,
          freeBytes: model.free,
          lowLimitBytes: Int64(model.prefs.low) * GB,
          diameter: 48)
        VStack(alignment: .leading, spacing: 2) {
          Text(L("监控合计", "Monitored")).font(.caption2).foregroundStyle(.secondary)
          Text(bytes(model.total))
            .font(.system(size: 15, weight: .bold, design: .rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
          HStack(spacing: 4) {
            Circle()
              .fill((model.free >= 0 && model.free < Int64(model.prefs.low) * GB) ? Color.orange : sea)
              .frame(width: 5, height: 5)
            Text(L("可用 ", "Free ") + (model.free < 0 ? "—" : bytes(model.free)))
              .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
              .lineLimit(1).minimumScaleFactor(0.75)
          }
        }
        Spacer(minLength: 0)
      }
      .padding(8)
      .background(.background.opacity(0.7), in: RoundedRectangle(cornerRadius: 10))
      .overlay(
        RoundedRectangle(cornerRadius: 10)
          .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
      .padding(.horizontal, 10)
      Divider().padding(.vertical, 7)
      ScrollView {
        VStack(spacing: 3) {
          ForEach(model.prefs.agents) { a in
            let size = model.data[a.id]?.size ?? 0
            let level = DiskSignal.level(size, model.delta(a.id,24))
            let over = level > 0 || size >= Int64(a.limit) * GB
            let warning: Color = level == 2 ? .red : .orange
            let selected = model.selection == a.id
            Button {
              if !model.editingMonitors { model.selection = a.id }
            } label: {
              HStack(spacing: 8) {
                AppGlyph(a: a)
                VStack(alignment: .leading, spacing: 3) {
                  HStack(spacing: 4) {
                    Text(model.pauseLabel(a.id) + a.name).font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                      .lineLimit(1)
                    Spacer(minLength: 2)
                    if over {
                      Image(systemName: "exclamationmark.circle.fill")
                        .font(.caption2).foregroundStyle(warning)
                    } else if a.running {
                      Circle().foregroundStyle(sea).frame(width: 6, height: 6)
                    }
                  }
                  HStack(spacing: 6) {
                    MiniUsageBar(
                      value: size, maxValue: maxAppSize,
                      color: over ? warning : sea, height: 4)
                    Text(bytes(size)).font(.caption2).monospacedDigit()
                      .foregroundStyle(.secondary).fixedSize()
                  }
                }
              }
              .padding(.trailing, model.editingMonitors ? 23 : 0)
              .padding(.horizontal, 8).padding(.vertical, 6)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(
                selected ? sea.opacity(0.14) : Color.clear,
                in: RoundedRectangle(cornerRadius: 9))
              .overlay(
                RoundedRectangle(cornerRadius: 9)
                  .strokeBorder(selected ? sea.opacity(0.35) : Color.clear, lineWidth: 1))
              .contentShape(Rectangle())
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
        }.padding(.horizontal, 12).padding(.top, 6).disabled(model.busy)
      }
      Divider().padding(.top, 6)
      HStack {
        Button {
          model.settings = true
        } label: {
          Label(L("设置与记录", "Settings & history"), systemImage: "gearshape")
            .font(.callout)
        }.buttonStyle(.plain)
        Spacer()
        Button {
          model.refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.buttonStyle(.plain).disabled(model.busy).help(L("重新扫描", "Rescan"))
      }.padding(10)
    }.frame(width: 234).background(.regularMaterial)
      .onChange(of: model.prefs.agents.isEmpty) { _, empty in
        if empty { model.editingMonitors = false }
      }
      .onDisappear { model.editingMonitors = false }
  }
}
struct Metric: View {
  var title: String, value: String
  var icon: String = "internaldrive"
  var tint: Color = sea

  var body: some View {
    HStack(spacing: 9) {
      ZStack {
        RoundedRectangle(cornerRadius: 8)
          .fill(tint.opacity(0.14))
          .frame(width: 30, height: 30)
        Image(systemName: icon)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(tint)
      }
      VStack(alignment: .leading, spacing: 1) {
        Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        Text(value).font(.system(size: 17, weight: .bold, design: .rounded))
          .lineLimit(1).minimumScaleFactor(0.65).monospacedDigit()
      }
      Spacer(minLength: 0)
    }
    .padding(9)
    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    .background(.secondary.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
  }
}
struct Dashboard: View {
  @ObservedObject var m: Model
  var onOpenStale: ((Int) -> Void)? = nil

  private var tierSegments: [BarSegment] {
    var safe: Int64 = 0
    var caution: Int64 = 0
    var keep: Int64 = 0
    for r in m.current.rows {
      switch DeletionAdvice.forRoot(r.root).tier {
      case .safe: safe += r.size
      case .caution: caution += r.size
      case .keep: keep += r.size
      }
    }
    return [
      BarSegment(id: "safe", label: L("建议可清", "Safe"), value: safe, color: sea),
      BarSegment(id: "caution", label: L("按需清理", "Review"), value: caution, color: .orange),
      BarSegment(id: "keep", label: L("建议保留", "Keep"), value: keep, color: .blue),
    ]
  }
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
      // 右侧统一单层滚动：仅固定精简顶栏与底部主操作栏，释放完整浏览高度
      VStack(spacing: 0) {
        top
          .padding(.horizontal, 18)
          .padding(.top, 12)
          .padding(.bottom, 8)
        Divider()
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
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
              }.padding(9).background(sea.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
            }
            summary
            if m.totalStale >= 500_000_000 || m.current.staleSize >= 100_000_000 {
              HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2).fill(Color.orange).frame(width: 4, height: 24)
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
                  Button {
                    onOpenStale(m.prefs.effectiveStaleDays)
                  } label: {
                    Label(L("查看长期未用", "Inspect stale"), systemImage: "arrow.right.circle.fill")
                  }.buttonStyle(.bordered).tint(.orange).controlSize(.small).fixedSize()
                }
              }
              .padding(.horizontal, 10).padding(.vertical, 7)
              .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
              .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.orange.opacity(0.25), lineWidth: 1))
            }
            controls
            rows
          }
          .padding(.horizontal, 18)
          .padding(.vertical, 10)
          .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        Divider()
        bottom
          .padding(.horizontal, 18)
          .padding(.vertical, 10)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(nsColor: .windowBackgroundColor))
  }
  var top: some View {
    HStack(spacing: 10) {
      AppGlyph(a: m.active)
      Text(m.active.name).font(.system(size: 22, weight: .bold)).lineLimit(1)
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
    let h1 = m.delta(m.selection, 1)
    let h24 = m.delta(m.selection, 24)
    return VStack(spacing: 8) {
      HStack(spacing: 8) {
        Metric(
          title: L("监控目录占用", "Monitored"), value: bytes(m.current.size),
          icon: "internaldrive.fill", tint: sea)
        Metric(
          title: L("近 1 小时变化", "1h change"), value: deltaLabel(h1),
          icon: h1 > 0 ? "arrow.up.right.circle.fill" : "clock.fill",
          tint: h1 > 0 ? .orange : .blue)
        Metric(
          title: L("近 24 小时变化", "24h change"), value: deltaLabel(h24),
          icon: "chart.line.uptrend.xyaxis", tint: h24 > 0 ? .orange : .indigo)
        Metric(
          title: L("符合清理规则", "Reviewable"), value: bytes(m.current.ready),
          icon: "sparkles", tint: m.current.ready > 0 ? sea : .secondary)
      }
      // CleanMyMac 风格安全分级多段彩条
      ProportionalBar(segments: tierSegments, barHeight: 8, showLegend: true)
      let points = m.comparableHistory(m.selection)
      if points.count > 1 {
        Chart(points, id: \.date) { p in
          AreaMark(x: .value(L("时间", "Time"), p.date), y: .value("GB", Double(p.size) / 1e9))
            .foregroundStyle(
              .linearGradient(
                colors: [sea.opacity(0.22), sea.opacity(0.02)], startPoint: .top, endPoint: .bottom)
            )
          LineMark(x: .value(L("时间", "Time"), p.date), y: .value("GB", Double(p.size) / 1e9))
            .foregroundStyle(sea)
            .interpolationMethod(.catmullRom)
        }.chartYAxis(.hidden).chartXAxis(.hidden).frame(height: 30).help(
          L("最近 7 天占用变化，从开始监控时记录", "Last seven days, from first scan"))
      }
    }
    .padding(10)
    .background(.background, in: RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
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
          Text(L("退出后记录", "Log on exit")).tag(1)
          if m.selection != shared { Text(L("自动移入废纸篓", "Auto Trash")).tag(2) }
        }.fixedSize()
      } else {
        Badge(text: L(m.selection == workspaceCacheID ? "工作区过程缓存 · 只读监控" : "自选应用 · 仅监控", "Monitor only"))
      }
    }.disabled(m.busy)
  }

  var rows: some View {
    let maxRowSize = m.current.rows.map(\.size).max() ?? 0
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text(L("目录明细", "Folders")).font(.headline)
        Spacer()
        Text(L("单击打开文件夹 · 右键复制路径", "Click to open · Right-click for path")).font(.caption)
          .foregroundStyle(.secondary)
      }
      Divider()
      LazyVStack(spacing: 6) {
        ForEach(m.current.rows.filter { !$0.root.browserCache || $0.size > 0 || $0.incomplete }) { row in
          FolderRow(row: row, staleDays: m.prefs.effectiveStaleDays, maxRowSize: maxRowSize)
        }
        if m.current.rows.isEmpty {
          VStack(spacing: 8) {
            Image(systemName: m.busy ? "hourglass" : "checkmark.circle")
              .font(.system(size: 28)).foregroundStyle(.secondary.opacity(0.6))
            Text(
              m.busy
                ? L("正在统计目录…", "Scanning…")
                : L("未找到可读取的缓存目录。请检查访问权限，或点「＋」添加实际数据目录。", "No readable cache folders found. Check access or add the data folder with +.")
            ).foregroundStyle(.secondary)
          }.frame(maxWidth: .infinity).padding(.vertical, 28)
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
      ).tint(sea).controlSize(.regular)
        .disabled(m.busy || m.current.items.isEmpty)
    }
  }
}
