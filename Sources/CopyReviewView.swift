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
  @State private var inspection: PackageInspection?
  @State private var inspecting = false
  @State private var includeContent: Bool

  init(
    group: CopyReview,
    finish: @escaping (Set<String>, Int) -> Void,
    reviewer: String = ""
  ) {
    self.group = group
    self.finish = finish
    self._reviewer = State(initialValue: reviewer)
    self._includeContent = State(initialValue: !group.exactBytes)
  }

  var activePrompt: String {
    includeContent ? group.detailedPrompt(inspection: inspection) : group.prompt
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(
          checking
            ? L("确认移入废纸篓", "Confirm move to Trash")
            : (group.exactBytes
              ? L("复核重复文件", "Review duplicates")
              : L("复核相似/多版本文件", "Review similar files"))
        ).font(.title2.bold())
        Spacer()
        Text(
          group.exactBytes
            ? "#\(group.entries[0].file.group)  ·  \(checking ? selection.count : group.entries.count) × \(bytes(group.entries[0].file.size))"
            : "#\(group.entries[0].file.group)  ·  \(checking ? selection.count : group.entries.count) 项"
        )
        .foregroundStyle(.secondary)
      }
      Text(
        checking
          ? L(
            "仅移动下方列出的文件。将再次核对状态，有变化就跳过。可从废纸篓恢复。",
            "Only the files below will move. Changed files are skipped. Restore from Trash.")
          : (group.exactBytes
            ? L(
              "SHA-256 和逐字节比对一致。勾选要移入废纸篓的副本，至少留一份。",
              "SHA-256 and bytes match. Check copies to move to Trash. Keep at least one.")
            : L(
              "已提取本地文件包条目与内容摘要供对比，确认差异后勾选要移入废纸篓的旧版本，至少留一份。",
              "Local package entries and text snippets loaded below. Keep at least one copy."))
      ).font(.callout)
      if !checking && (inspecting || !(inspection?.comparison ?? "").isEmpty) {
        HStack(spacing: 6) {
          if inspecting { ProgressView().controlSize(.mini) }
          Text(
            inspecting
              ? L("正在读取本地文件包与内容摘要…", "Inspecting local package contents…")
              : L("本地查包：", "Local inspect: ") + (inspection?.comparison ?? "")
          )
          .font(.caption).foregroundStyle(sea).lineLimit(2)
          .help(inspection?.comparison ?? "")
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(sea.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
      }
      ScrollView {
        let localGuide = group.localGuidance
        LazyVStack(spacing: 7) {
          ForEach(group.entries.filter { !checking || selection.contains($0.id) }) { e in
            let item = inspection?.items.first(where: { $0.path == e.path })
            let dg = localGuide[e.path]
            HStack(alignment: .top) {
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
                  Text(bytes(e.file.size)).monospacedDigit()
                  if let s = e.stamp {
                    Text(dateLabel(Date(timeIntervalSince1970: Double(s.modified))))
                  } else {
                    Text(L("文件受保护或已变化", "Protected or changed")).foregroundStyle(.orange)
                  }
                  if e.copyName { Text(L("疑似副本名", "Copy-like name")) }
                  if !e.writers.isEmpty { Text(e.writers.joined(separator: ", ")) }
                  if !checking, let dg {
                    Badge(text: dg.badge, color: dg.tier.color)
                  }
                  if !checking && advice?.keep == e.id {
                    Badge(text: L("AI 建议保留", "AI keeper"), color: sea)
                  }
                }.font(.caption)
                if !checking, let dg {
                  Text(dg.reason).font(.caption2).foregroundStyle(dg.tier.color)
                    .lineLimit(1).truncationMode(.tail)
                }
                Text(verbatim: e.path).textSelection(.enabled).fixedSize(
                  horizontal: false, vertical: true)
                if !checking, let item, (!item.entries.isEmpty || !item.text_preview.isEmpty) {
                  let info =
                    !item.entries.isEmpty
                    ? L("包内 \(item.entry_count ?? item.entries.count) 项：", "Entries (\(item.entry_count ?? item.entries.count)): ")
                      + item.entries.prefix(6).joined(separator: ", ")
                    : L("摘要：", "Preview: ")
                      + String(item.text_preview.replacingOccurrences(of: "\n", with: " ").prefix(120))
                  Text(verbatim: info).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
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
        Toggle(
          L("向所选 Agent 附带文件名、包内条目与内容摘要（推荐用于相似文件判断）", "Include filenames, package entries and content snippets"),
          isOn: $includeContent
        ).font(.caption)
        ReviewAssistant(
          agents: group.agents, prompt: activePrompt, recommendation: L("建议保留", "Keep"),
          includesContent: includeContent,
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
    }
    .disabled(busy).interactiveDismissDisabled(busy)
    .padding(20).frame(width: 780, height: 568)
    .task {
      inspecting = true
      inspection = await runPackageInspect(paths: group.entries.map(\.path))
      inspecting = false
    }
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
  var includesContent: Bool = false
  let parse: (String) -> CopyReview.Advice?
  @Binding var busy: Bool
  @Binding var advice: CopyReview.Advice?
  @State private var models: [String] = []
  @Binding var reviewer: String
  @State private var message = ""
  @State private var pasted = ""
  @State private var handoff = false

  private let codex = CodexReviewer.installed
  private let claude = ClaudeReviewer.installed
  private let gemini = GeminiReviewer.installed
  var manualOptions: [String] { manualAgentOptions(enabled: agents) }

  var isCodex: Bool { reviewer == "@codex" }
  var isClaude: Bool { reviewer == "@claude" }
  var isGemini: Bool { reviewer == "@gemini" }
  var isDirect: Bool { isCodex || isClaude || isGemini }
  var local: Bool { !isDirect && models.contains(reviewer) }

  var body: some View {
    HStack {
      Picker(L("辅助判断", "Assistant"), selection: $reviewer) {
        Text(L("仅本地比对", "No model")).tag("")
        Text(L("Codex · 直接调用", "Codex · direct")).tag("@codex")
        if claude != nil {
          Text(L("Claude Code · 直接调用", "Claude Code · direct")).tag("@claude")
        }
        if gemini != nil {
          Text(L("Gemini CLI · 直接调用", "Gemini CLI · direct")).tag("@gemini")
        }
        ForEach(models, id: \.self) { model in Text("Ollama · " + model).tag(model) }
        ForEach(manualOptions, id: \.self) { a in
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
        isCodex
        ? "OpenAI · Codex CLI"
        : isClaude
          ? "Anthropic · Claude Code CLI"
          : isGemini
            ? "Google · Gemini CLI"
            : local
              ? "Ollama · \(reviewer) · \(LocalReviewer.endpoint)generate"
              : String(reviewer.dropFirst(6))
      Text(L("接收方  ", "Recipient  ") + recipient).font(.callout.bold()).lineLimit(2)
      Text(
        isDirect
          ? (includesContent
            ? L(
              "将发送下方提示（含文件名、包内条目与内容摘要），CLI 可能附带账号与运行环境信息并消耗额度。",
              "Sends prompt below including filenames, entries and snippets. CLI usage may be billed.")
            : L(
              "仅提交下方编号和特征，不附带文件名、路径或正文。CLI 可能消耗额度。",
              "Only the prompt below, without names, paths or contents."))
          : (local
            ? L(
              "下方是完整提示，仅发送到本机 Ollama 服务（127.0.0.1:11434），不离开电脑。",
              "Sent strictly to local Ollama (127.0.0.1:11434).")
            : L(
              "复制下方完整提示，自行粘贴到所选 Agent（如 WorkBuddy / Antigravity / DeepSeek Harness / 豆包）后再粘回 JSON 建议。",
              "Copy prompt to your chosen agent and paste its JSON reply below."))
      ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        Text(verbatim: prompt).font(.caption.monospaced()).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
      }.frame(height: 68).padding(6).background(
        .secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
      HStack {
        if isCodex {
          if let codex {
            if prompt.utf8.count > CodexReviewer.limit {
              Text(L("候选内容过长，请关闭摘要或缩小范围。", "Prompt too large. Narrow scope."))
            } else {
              Button(L("同意本次发送给 Codex 并分析", "Send once to Codex")) {
                runCodex(codex)
              }
              Text(busy ? L("分析中，最长 90 秒", "Analyzing, up to 90s") : codex.executable.path)
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                .help(codex.executable.path)
            }
          } else {
            Text(L("未检测到原生 Codex CLI，可改选本机模型或手动交接。", "Native Codex CLI missing."))
          }
        } else if isClaude, let claude {
          Button(L("同意本次发送给 Claude Code 并分析", "Send once to Claude Code")) {
            runClaude(claude)
          }
          Text(busy ? L("分析中，最长 90 秒", "Analyzing, up to 90s") : claude.executable.path)
            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        } else if isGemini, let gemini {
          Button(L("同意本次发送给 Gemini CLI 并分析", "Send once to Gemini CLI")) {
            runGemini(gemini)
          }
          Text(busy ? L("分析中，最长 90 秒", "Analyzing, up to 90s") : gemini.executable.path)
            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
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
    guard !busy && isCodex else { return }
    busy = true
    message = ""
    advice = nil
    Task {
      defer { busy = false }
      do {
        receive(try await client.ask(prompt))
      } catch CodexReviewer.Failure.unavailable {
        message = L("请检查 Codex CLI 登录状态，或改用手动交接。", "Check Codex CLI sign-in.")
      } catch CodexReviewer.Failure.timeout {
        message = L("请求超时，已停止等待，未自动重试。", "Request timed out.")
      } catch {
        message = L("调用失败，请检查 CLI 版本、登录或网络。", "CLI request failed.")
      }
    }
  }

  func runClaude(_ client: ClaudeReviewer) {
    guard !busy && isClaude else { return }
    busy = true
    message = ""
    advice = nil
    Task {
      defer { busy = false }
      do { receive(try await client.ask(prompt)) } catch {
        message = L("Claude Code 调用失败，可改用本机 Ollama 或手动交接。", "Claude Code failed.")
      }
    }
  }

  func runGemini(_ client: GeminiReviewer) {
    guard !busy && isGemini else { return }
    busy = true
    message = ""
    advice = nil
    Task {
      defer { busy = false }
      do { receive(try await client.ask(prompt)) } catch {
        message = L("Gemini CLI 调用失败，可改用本机 Ollama 或手动交接。", "Gemini CLI failed.")
      }
    }
  }

  func receive(_ text: String) {
    advice = parse(extractJSONObject(text))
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
          "从已归组的重复/相似文件里找出优先复核的一组。模型无法选择或移动文件。",
          "Prioritize one group. The model cannot select or move files."))
      Text(
        L(
          "本地排序 · 按冗余大小列出前三组，跨目录时请核对用途。",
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
