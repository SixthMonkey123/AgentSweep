import SwiftUI

struct UsageMessage: Codable, Identifiable {
  let id: UUID
  let date: Date
  let text: String
  let agentID: String?
  let key: String

  var icon: String {
    if key.hasPrefix("review24") || key.hasPrefix("growth") { return "chart.line.uptrend.xyaxis" }
    if key.hasPrefix("new") { return "app.badge" }
    if key.hasPrefix("exit") { return "clock" }
    if key.hasPrefix("missing") { return "folder.badge.questionmark" }
    return "internaldrive"
  }
}

struct UsageLogButton: View {
  @ObservedObject var model: Model
  var select: (String?) -> Void
  @State private var open = false

  var body: some View {
    let title = L("占用增长日志", "Storage activity")
    let latest = model.prefs.usageLog?.first?.id
    let unread = latest != nil && latest != model.prefs.lastReadUsage
    Button { open.toggle() } label: {
      Image(systemName: "bell")
        .font(.system(size: 15, weight: .medium))
        .frame(width: 30, height: 30)
        .contentShape(Rectangle())
        .overlay(alignment: .topTrailing) {
          if unread {
            Circle().fill(sea).frame(width: 7, height: 7).padding(3)
          }
        }
    }
    .buttonStyle(.plain).help(title)
    .accessibilityLabel(title)
    .accessibilityValue(unread ? L("有未读消息", "Unread") : "")
    .accessibilityIdentifier("storage.log")
    .popover(isPresented: $open, arrowEdge: .bottom) {
      UsageLogView(model: model) { id in
        open = false
        select(id)
      }
      .onAppear { model.markUsageRead() }
      .onChange(of: latest) { _, _ in if open { model.markUsageRead() } }
    }
  }
}

struct UsageLogView: View {
  @ObservedObject var model: Model
  var select: (String?) -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    let messages = model.prefs.usageLog ?? []
    VStack(spacing: 0) {
      HStack {
        Text(L("占用增长日志", "Storage activity")).font(.headline)
        Spacer()
        Text(L("最近 \(messages.count) 条", "\(messages.count) recent")).font(.caption)
          .foregroundStyle(.secondary)
        Button { dismiss() } label: {
          Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .focusEffectDisabled()
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel(L("关闭", "Close"))
      }.padding(16)
      Divider()
      if messages.isEmpty {
        VStack(spacing: 10) {
          Image(systemName: "chart.line.uptrend.xyaxis").font(.title).foregroundStyle(sea)
          Text(L("暂无监控消息", "No storage activity yet")).font(.headline)
          Text(L("占用和增长提醒会显示在这里。", "Usage and growth alerts will appear here."))
            .foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(messages) { message in
              let available = message.agentID.map { id in
                model.prefs.agents.contains { $0.id == id }
              } ?? true
              Button { select(message.agentID) } label: {
                HStack(alignment: .top, spacing: 12) {
                  Image(systemName: message.icon).font(.body).foregroundStyle(sea)
                    .frame(width: 30, height: 30)
                    .background(sea.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
                  VStack(alignment: .leading, spacing: 4) {
                    Text(dateLabel(message.date)).font(.caption).monospacedDigit()
                      .foregroundStyle(.secondary)
                    Text(message.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                  }.frame(maxWidth: .infinity, alignment: .leading)
                  if available {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                  }
                }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
              }.buttonStyle(.plain).disabled(!available)
              Divider().padding(.leading, 58)
            }
          }
        }
      }
    }.frame(width: 380, height: messages.isEmpty ? 210 : 410)
  }
}
