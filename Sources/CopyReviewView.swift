import SwiftUI

struct CopyReviewView: View {
  let group: CopyReview
  let finish: (Set<String>, Int) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var selection = Set<Int>()
  @State private var checking = false
  @State private var busy = false
  @State private var advice: CopyReview.Advice?
  @State var reviewer = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(checking ? L("确认移入废纸篓", "Confirm move to Trash") : L("复核重复文件", "Review duplicates"))
          .font(.title2.bold())
        Spacer()
        Text(
          "#\(group.entries[0].file.group)  ·  \(checking ? selection.count : group.entries.count) × \(bytes(group.entries[0].file.size))"
        )
        .foregroundStyle(.secondary)
      }
      Text(
        checking
          ? L(
            "仅移动下方列出的文件。将再次核对内容，有变化就跳过。可从废纸篓恢复。",
            "Only the files below will move. Changed files are skipped. Restore from Trash.")
          : L(
            "SHA-256 和逐字节比对一致。勾选要移入废纸篓的副本，至少留一份。",
            "SHA-256 and bytes match. Check copies to move to Trash. Keep at least one."))
      ScrollView {
        LazyVStack(spacing: 7) {
          ForEach(group.entries.filter { !checking || selection.contains($0.id) }) { e in
            HStack {
              if !checking {
                Toggle(
                  "",
                  isOn: Binding(
                    get: { selection.contains(e.id) },
                    set: { on in
                      if on { selection.insert(e.id) } else { selection.remove(e.id) }
                    })
                ).toggleStyle(.checkbox).labelsHidden()
                  .accessibilityLabel(Text(L("移入废纸篓", "Move to Trash") + " #\(e.id)"))
                  .disabled(
                    e.stamp == nil
                      || (!selection.contains(e.id) && selection.count >= group.entries.count - 1))
              }
              VStack(alignment: .leading, spacing: 3) {
                HStack {
                  Text("#\(e.id)").bold()
                  if let s = e.stamp {
                    Text(dateLabel(Date(timeIntervalSince1970: Double(s.modified))))
                  } else {
                    Text(L("文件受保护或已变化", "Protected or changed")).foregroundStyle(.orange)
                  }
                  if e.copyName { Text(L("疑似副本名", "Copy-like name")) }
                  Text(e.writers.joined(separator: ", "))
                  if !checking && advice?.keep == e.id {
                    Badge(text: L("建议保留", "Suggested keeper"), color: sea)
                  }
                }.font(.caption)
                Text(verbatim: e.path).textSelection(.enabled).fixedSize(
                  horizontal: false, vertical: true)
              }.frame(maxWidth: .infinity, alignment: .leading)
              Button {
                FinderActions.open(e.path, fileAllowed: true)
              } label: {
                Image(systemName: "folder")
              }.accessibilityLabel(L("在访达中显示", "Reveal in Finder"))
                .help(L("在访达中显示", "Reveal in Finder"))
            }.padding(9).background(
              .secondary.opacity(0.075), in: RoundedRectangle(cornerRadius: 8))
          }
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
      if !checking {
        ReviewAssistant(
          agents: group.agents, prompt: group.prompt, recommendation: L("建议保留", "Keep"),
          parse: group.parse, busy: $busy, advice: $advice, reviewer: $reviewer)
      }
      Divider()
      HStack {
        Button(checking ? L("返回", "Back") : L("关闭", "Close")) {
          if checking {
            advice = nil
            checking = false
          } else {
            dismiss()
          }
        }.keyboardShortcut(.cancelAction)
        if busy { ProgressView().controlSize(.small) }
        Spacer()
        Text(L("已选 \(selection.count) 份", "\(selection.count) checked"))
        Button(checking ? L("确认移入废纸篓", "Move to Trash") : L("核对所选…", "Review selection…")) {
          if checking {
            move()
          } else {
            reviewer = ""
            checking = true
          }
        }.disabled(selection.isEmpty || selection.count >= group.entries.count)
      }
    }.disabled(busy).interactiveDismissDisabled(busy).padding(20).frame(width: 780, height: 568)
  }

  func move() {
    busy = true
    let selected = selection
    let review = group
    Task {
      let moved = await Task.detached(priority: .userInitiated) {
        review.move(selected) { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
      }.value
      let paths = Set(review.entries.filter { moved.contains($0.id) }.map(\.path))
      busy = false
      finish(paths, selected.count - moved.count)
      dismiss()
    }
  }
}

struct ReviewAssistant: View {
  let agents: [String]
  let prompt: String
  let recommendation: String
  let parse: (String) -> CopyReview.Advice?
  @Binding var busy: Bool
  @Binding var advice: CopyReview.Advice?
  @State private var models: [String] = []
  @Binding var reviewer: String
  @State private var message = ""
  @State private var pasted = ""
  @State private var handoff = false
  private let codex = CodexReviewer.installed
  var direct: Bool { reviewer == "@codex" }
  var local: Bool { !direct && models.contains(reviewer) }
  var body: some View {
    HStack {
      Picker(L("辅助判断", "Assistant"), selection: $reviewer) {
        Text(L("仅本地比对", "No model")).tag("")
        Text(L("Codex · 直接调用", "Codex · direct")).tag("@codex")
        ForEach(models, id: \.self) { model in Text("Ollama · " + model).tag(model) }
        ForEach(agents, id: \.self) { a in
          Text(a + L(" · 手动交接", " · manual")).tag("agent:" + a)
        }
      }.frame(maxWidth: 380).onChange(of: reviewer) { _, _ in
        message = ""
        pasted = ""
        advice = nil
        handoff = false
      }
      Button(L("检测本机 Ollama", "Find local models")) {
        busy = true
        Task {
          defer { busy = false }
          do {
            let found = try await LocalReviewer.models()
            models = found
            reviewer = found.first ?? ""
            message = found.isEmpty ? L("未找到本地模型", "No local models") : ""
          } catch { message = L("无法连接本机 Ollama", "Local Ollama unavailable") }
        }
      }
    }
    if !reviewer.isEmpty {
      let recipient =
        direct
        ? "OpenAI · Codex CLI"
        : local
          ? "Ollama · \(reviewer) · \(LocalReviewer.endpoint)generate"
          : String(reviewer.dropFirst(6))
      Text(L("接收方  ", "Recipient  ") + recipient).font(.callout.bold()).lineLimit(2)
      if direct {
        Text(
          L(
            "仅提交下方编号和特征，不附带文件名、路径或正文。CLI 会发送账号与运行环境信息，可能消耗额度。",
            "Only the prompt below, without file paths, names or contents. CLI adds account and runtime data. Usage may be billed."
          )
        ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      } else {
        Text(
          local
            ? L(
              "下方是完整提示，不含路径、文件名或正文。仅在信任本机服务时运行。",
              "Full prompt below, without paths, names or content. Only use a trusted local service."
            )
            : L(
              "仅复制下方提示，剪贴板可能同步。自行粘贴到所选 Agent 后可能由云端处理，请粘回 JSON。",
              "Clipboard sync may apply. Paste into the chosen agent, which may use cloud services. Paste its JSON reply below."
            )
        )
        .font(.caption).foregroundStyle(.secondary)
      }
      ScrollView {
        Text(verbatim: prompt).font(.caption.monospaced()).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
      }.frame(height: 78).padding(6).background(
        .secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
      HStack {
        if direct {
          if let codex {
            if prompt.utf8.count > CodexReviewer.limit {
              Text(L("候选过多，请缩小目录范围。", "Too many candidates. Narrow the scan."))
            } else {
              Button(L("同意本次发送给 OpenAI 并分析", "Send once to OpenAI for analysis")) {
                runCodex(codex)
              }
              Text(busy ? L("分析中，最长 90 秒", "Analyzing, up to 90s") : codex.executable.path)
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                .help(codex.executable.path)
            }
          } else {
            Text(
              L(
                "未检测到原生 Codex CLI，可改选本机模型或手动交接。",
                "Native Codex CLI missing. Choose local or manual review."))
          }
        } else if local {
          Button(L("同意并调用本机模型", "Allow and run locally")) {
            busy = true
            message = ""
            advice = nil
            Task {
              defer { busy = false }
              do { receive(try await LocalReviewer.ask(reviewer, prompt)) } catch {
                message = L("调用失败，可继续人工复核。", "Request failed. Review manually.")
              }
            }
          }
        } else {
          Button(L("同意并复制提示", "Allow and copy")) {
            FinderActions.copy(prompt)
            handoff = true
          }
          if handoff {
            TextField(L("在此粘贴 JSON", "Paste JSON here"), text: $pasted)
            Button(L("读取建议", "Read advice")) { receive(pasted) }
          }
        }
      }
    }
    if let advice {
      let label = advice.keep == 0 ? L("无法确定", "Uncertain") : recommendation + " #\(advice.keep)"
      Text(verbatim: label + " · " + advice.reason).lineLimit(2).help(advice.reason)
        .foregroundStyle(sea)
    }
    if !message.isEmpty { Text(message).foregroundStyle(.orange) }
  }
  func runCodex(_ client: CodexReviewer) {
    guard !busy && direct else { return }
    busy = true
    message = ""
    advice = nil
    Task {
      defer { busy = false }
      do {
        receive(try await client.ask(prompt))
      } catch CodexReviewer.Failure.unavailable {
        message = L("请检查 Codex CLI 登录状态，或改用手动交接。", "Check Codex CLI sign-in or use manual review.")
      } catch CodexReviewer.Failure.timeout {
        message = L("请求超时，已停止等待，未自动重试。", "Request timed out. No automatic retry.")
      } catch {
        message = L(
          "调用失败，请检查 CLI 版本、登录或网络。可继续人工复核。",
          "Check CLI version, login or network. Manual review remains available.")
      }
    }
  }

  func receive(_ text: String) {
    advice = parse(text)
    message = advice == nil ? L("建议格式或编号无效，请人工复核。", "Invalid response or ID. Review manually.") : ""
  }
}

struct CopySearchView: View {
  let search: CopyReview.Search
  let review: (Int) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var busy = false
  @State private var advice: CopyReview.Advice?
  @State var reviewer = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(
        L("智能查找 · \(search.ids.count) 组重复文件", "Find with AI · \(search.ids.count) duplicate groups")
      ).font(.title2.bold())
      Text(
        L(
          "从已验证的重复组里找出优先复核的一组。模型无法选择或移动文件。",
          "Prioritize one verified group. The model cannot select or move files."))
      Text(
        L(
          "本地排序 · 按副本总大小列出前三组，跨目录时请核对用途。",
          "Local ranking · Top three by extra bytes. Check references across folders.")
      )
      .font(.caption).foregroundStyle(.secondary)
      ForEach(search.ranked.prefix(3)) { item in
        HStack {
          Text("#\(item.id)").bold()
          Text(item.summary).font(.callout)
          Spacer()
          Button(L("复核…", "Review…")) { review(item.id) }
        }
      }
      ReviewAssistant(
        agents: search.agents, prompt: search.prompt, recommendation: L("优先复核", "Review group"),
        parse: search.parse, busy: $busy, advice: $advice, reviewer: $reviewer)
      if let advice, let selected = search.ranked.first(where: { $0.id == advice.keep }) {
        Text(selected.summary).font(.caption)
      }
      Divider()
      HStack {
        Button(L("取消", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        if busy { ProgressView().controlSize(.small) }
        Spacer()
        if let advice, advice.keep > 0 {
          Button(L("查看第 \(advice.keep) 组", "Review group \(advice.keep)")) { review(advice.keep) }
            .buttonStyle(.borderedProminent)
        }
      }
    }.padding(22).frame(width: 720).disabled(busy).interactiveDismissDisabled(busy)
  }
}
