import AppKit
import SwiftUI

struct AgentJudgeView: View {
  let request: BatchJudgeRequest
  let apply: ([String: AIVerdict], Bool) -> Void
  @Environment(\.dismiss) private var dismiss

  @State private var reviewer = "@codex"
  @State private var models = [String]()
  @State private var includeContent = true
  @State private var inspection: PackageInspection?
  @State private var inspecting = false
  @State private var busy = false
  @State private var message = ""
  @State private var pasted = ""
  @State private var watchingHandoff = false
  @State private var watcher: Timer?
  @State private var summary = ""
  @State private var verdicts = [String: AIVerdict]()
  @State private var customCommand =
    UserDefaults.standard.string(forKey: BatchJudgeRequest.customCommandDefaultsKey) ?? ""

  private let codex = CodexReviewer.installed
  private let claude = ClaudeReviewer.installed
  private let gemini = GeminiReviewer.installed

  var manualOptions: [String] { manualAgentOptions(enabled: request.enabledAgents) }
  var isCodex: Bool { reviewer == "@codex" }
  var isClaude: Bool { reviewer == "@claude" }
  var isGemini: Bool { reviewer == "@gemini" }
  var isCustom: Bool { reviewer == "@custom" }
  var isLocal: Bool { models.contains(reviewer) }
  var isDesktop: Bool { reviewer.hasPrefix("agent:") }
  var desktopName: String { String(reviewer.dropFirst(6)) }
  var activeAgentLabel: String {
    if isCodex { return "Codex" }
    if isClaude { return "Claude Code" }
    if isGemini { return "Gemini CLI" }
    if isCustom { return L("自定义 Agent", "Custom Agent") }
    if isLocal { return "Ollama·\(reviewer)" }
    if isDesktop { return desktopName }
    return "Agent"
  }
  var totalBytes: Int64 { request.rows.reduce(Int64(0)) { $0 + max(0, $1.size) } }
  var currentPrompt: String {
    request.buildPrompt(
      inspection: inspection,
      includeContent: includeContent,
      includeFileCallback: isDesktop || isCustom)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        Label(
          L("交给任意 Agent 深度判断", "Deep review by any Agent"), systemImage: "sparkles"
        ).font(.title2.bold()).foregroundStyle(.primary)
        Spacer()
        Text("\(request.rows.count) 项 · \(bytes(totalBytes))").foregroundStyle(.secondary)
          .monospacedDigit()
      }
      Text(
        L(
          "列表标签仅为本地规则初筛。这里可将待选文件（含包内条目与内容摘要）反向发给任意 Agent 深度思考该删还是该留；Agent 仅返回建议，不会直接删除文件。",
          "Local tags are rule-based hints. Send items to any Agent for deep LLM review. Agents only advise and never delete files directly.")
      ).font(.callout).foregroundStyle(.secondary)

      HStack(spacing: 10) {
        Toggle(
          L("附带包内条目与内容摘要（推荐）", "Include package entries & snippets"),
          isOn: $includeContent
        ).font(.caption)
        if inspecting {
          ProgressView().controlSize(.mini)
          Text(L("正在提取本地文件包摘要…", "Inspecting packages…")).font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        Picker(L("目标 Agent", "Agent"), selection: $reviewer) {
          Text(L("Codex CLI · 直接调用", "Codex CLI · direct")).tag("@codex")
          if claude != nil {
            Text(L("Claude Code · 直接调用", "Claude Code · direct")).tag("@claude")
          }
          if gemini != nil {
            Text(L("Gemini CLI · 直接调用", "Gemini CLI · direct")).tag("@gemini")
          }
          ForEach(models, id: \.self) { m in Text("Ollama · \(m)").tag(m) }
          ForEach(manualOptions, id: \.self) { name in
            Text(name + L(" · 一键交接（自动回传）", " · handoff + auto-callback")).tag("agent:\(name)")
          }
          Text(L("自定义命令（反向调用接口）", "Custom CLI command")).tag("@custom")
        }.frame(maxWidth: 340).onChange(of: reviewer) { _, _ in
          message = ""
          stopWatcher()
        }
        Button(L("检测 Ollama", "Find Ollama")) {
          detectOllama()
        }.controlSize(.small)
      }

      if isCustom {
        VStack(alignment: .leading, spacing: 4) {
          TextField(
            L(
              "例如：my-agent --prompt-file {prompt_file}（也支持 stdin 与环境变量 AGENTSWEEP_PAYLOAD_FILE）",
              "e.g. my-agent --prompt-file {prompt_file} (stdin & env vars also supported)"),
            text: $customCommand
          ).textFieldStyle(.roundedBorder)
            .onChange(of: customCommand) { _, newVal in
              UserDefaults.standard.set(newVal, forKey: BatchJudgeRequest.customCommandDefaultsKey)
            }
          Text(
            L(
              "支持占位符 {prompt_file} / {payload_file} / {verdict_file}；命令退出码为 0 后将自动读取 verdict 文件或 stdout JSON。",
              "Placeholders: {prompt_file}, {payload_file}, {verdict_file}. Reads verdict file or stdout JSON.")
          ).font(.caption2).foregroundStyle(.secondary)
        }
      }

      HStack(spacing: 8) {
        if isCodex {
          Button(L("发送给 Codex 深度分析", "Analyze with Codex")) { runCodex() }
            .buttonStyle(.borderedProminent).tint(sea).disabled(busy || codex == nil)
          if codex == nil {
            Text(L("未检测到 Codex CLI", "Codex CLI not found")).font(.caption).foregroundStyle(.orange)
          }
        } else if isClaude {
          Button(L("发送给 Claude Code 深度分析", "Analyze with Claude Code")) { runClaude() }
            .buttonStyle(.borderedProminent).tint(sea).disabled(busy || claude == nil)
        } else if isGemini {
          Button(L("发送给 Gemini CLI 深度分析", "Analyze with Gemini CLI")) { runGemini() }
            .buttonStyle(.borderedProminent).tint(sea).disabled(busy || gemini == nil)
        } else if isLocal {
          Button(L("调用本机 Ollama 深度分析", "Analyze locally")) { runOllama() }
            .buttonStyle(.borderedProminent).tint(sea).disabled(busy)
        } else if isCustom {
          Button(L("执行自定义 Agent 命令", "Run custom Agent")) { runCustom() }
            .buttonStyle(.borderedProminent).tint(sea)
            .disabled(busy || customCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } else if isDesktop {
          Button(L("复制指令并打开 \(desktopName)", "Copy & open \(desktopName)")) {
            launchDesktopHandoff()
          }.buttonStyle(.borderedProminent).tint(sea).disabled(busy)
          Button(L("仅复制指令", "Copy prompt")) { copyOnlyHandoff() }.disabled(busy)
          Button(L("读取回传文件", "Read callback")) { tryLoadVerdictFile(silent: false) }
            .disabled(busy)
        }
        if busy {
          ProgressView().controlSize(.small)
          Text(L("正在等待 \(activeAgentLabel) 深度分析…", "Waiting for \(activeAgentLabel)…"))
            .font(.caption).foregroundStyle(.secondary)
        } else if watchingHandoff {
          ProgressView().controlSize(.mini)
          Text(L("正在监听 latest-verdict.json 自动回传…", "Watching latest-verdict.json…"))
            .font(.caption).foregroundStyle(sea)
        }
        Spacer()
      }

      if isDesktop {
        HStack(spacing: 6) {
          TextField(
            L("如对方未写文件，可把返回的 JSON 粘贴到这里", "Or paste Agent JSON reply here"),
            text: $pasted
          ).textFieldStyle(.roundedBorder)
          Button(L("读取粘贴", "Parse")) { receive(pasted, fromFile: false) }
          Button(L("读剪贴板", "From clipboard")) {
            let clip = NSPasteboard.general.string(forType: .string) ?? ""
            pasted = clip
            receive(clip, fromFile: false)
          }
        }.controlSize(.small)
      }

      if !message.isEmpty {
        Text(message).font(.caption).foregroundStyle(.orange).lineLimit(2)
      }
      if !summary.isEmpty {
        HStack(spacing: 6) {
          Image(systemName: "sparkles").foregroundStyle(sea)
          Text(summary).font(.callout).lineLimit(2)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(sea.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
      }

      Divider()
      ScrollView {
        LazyVStack(spacing: 6) {
          ForEach(Array(request.rows.enumerated()), id: \.element.path) { idx, row in
            let v = verdicts[row.path]
            HStack(alignment: .top, spacing: 10) {
              Text("#\(idx + 1)").font(.caption.bold()).foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
              VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                  Text(url(row.path).lastPathComponent).font(.callout.weight(.medium))
                    .lineLimit(1).truncationMode(.middle)
                  if let v {
                    Badge(text: "\(v.agent) · \(v.action.label)", color: v.action.color)
                  } else if let g = DeletionAdvice.forResultFile(row) {
                    Badge(text: L("规则：", "Rule: ") + g.tier.label, color: .secondary)
                  }
                }
                if let v {
                  Text(v.reason).font(.caption).foregroundStyle(v.action.color).lineLimit(2)
                }
                Text(row.path).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                  .truncationMode(.middle)
              }
              Spacer()
              Text(bytes(row.size)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(8)
            .background(
              (v?.action == .delete ? sea.opacity(0.07) : Color.secondary.opacity(0.06)),
              in: RoundedRectangle(cornerRadius: 8))
          }
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)

      Divider()
      HStack {
        Button(L("关闭", "Close")) { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        if !verdicts.isEmpty {
          let delCount = verdicts.values.filter { $0.action == .delete }.count
          Button(L("仅写入建议到列表", "Apply badges only")) {
            apply(verdicts, false)
            dismiss()
          }
          Button(
            L("应用建议并勾选「AI 建议可删」(\(delCount))", "Apply & select deletable (\(delCount))")
          ) {
            apply(verdicts, true)
            dismiss()
          }.buttonStyle(.borderedProminent).tint(sea)
        }
      }
    }
    .padding(20)
    .frame(width: 820, height: 610)
    .task {
      inspecting = true
      inspection = await runPackageInspect(paths: request.rows.map(\.path))
      inspecting = false
    }
    .onDisappear { stopWatcher() }
  }

  private func detectOllama() {
    busy = true
    Task {
      defer { busy = false }
      do {
        let found = try await LocalReviewer.models()
        models = found
        if let first = found.first {
          reviewer = first
          message = L("已检测到 \(found.count) 个本机 Ollama 模型", "Found \(found.count) local Ollama models")
        } else {
          message = L("未找到本地 Ollama 模型", "No local Ollama models")
        }
      } catch {
        message = L("无法连接本机 Ollama（127.0.0.1:11434）", "Local Ollama unavailable")
      }
    }
  }

  private func runCodex() {
    guard let codex, !busy else { return }
    busy = true
    message = ""
    let prompt = currentPrompt
    Task {
      defer { busy = false }
      do {
        let reply = try await codex.ask(prompt, schemaOverride: BatchJudgeRequest.codexJSONSchema)
        receive(reply, fromFile: false)
      } catch CodexReviewer.Failure.tooLarge {
        message = L("内容过长，请取消勾选「附带包内条目」或减少选中数量。", "Prompt too large; reduce items.")
      } catch CodexReviewer.Failure.unavailable {
        message = L("请检查 Codex CLI 登录状态，或改用一键交接。", "Check Codex CLI sign-in.")
      } catch CodexReviewer.Failure.timeout {
        message = L("Codex 请求超时，可缩小范围或换其他 Agent。", "Codex timed out.")
      } catch {
        message = L("Codex 调用失败，可改选桌面端一键交接或 Ollama。", "Codex call failed.")
      }
    }
  }

  private func runClaude() {
    guard let claude, !busy else { return }
    busy = true
    message = ""
    let prompt = currentPrompt
    Task {
      defer { busy = false }
      do {
        receive(try await claude.ask(prompt), fromFile: false)
      } catch {
        message = L("Claude Code 调用失败。", "Claude Code failed.")
      }
    }
  }

  private func runGemini() {
    guard let gemini, !busy else { return }
    busy = true
    message = ""
    let prompt = currentPrompt
    Task {
      defer { busy = false }
      do {
        receive(try await gemini.ask(prompt), fromFile: false)
      } catch {
        message = L("Gemini CLI 调用失败。", "Gemini CLI failed.")
      }
    }
  }

  private func runOllama() {
    guard isLocal, !busy else { return }
    busy = true
    message = ""
    let prompt = currentPrompt
    let model = reviewer
    Task {
      defer { busy = false }
      do {
        receive(try await LocalReviewer.ask(model, prompt, numPredict: 2048), fromFile: false)
      } catch {
        message = L("Ollama 调用失败，请确认模型已就绪。", "Ollama request failed.")
      }
    }
  }

  private func runCustom() {
    guard !busy else { return }
    busy = true
    message = ""
    let cmd = customCommand
    let prompt = currentPrompt
    Task {
      defer { busy = false }
      do {
        let files = try request.writeHandoffFiles(
          inspection: inspection, includeContent: includeContent)
        let reply = try await BatchJudgeRequest.runCustomCommand(
          cmd,
          promptURL: files.promptURL,
          payloadURL: files.payloadURL,
          verdictURL: files.verdictURL,
          prompt: prompt)
        receive(reply, fromFile: false)
      } catch {
        message = L("自定义命令执行失败或返回格式无效。", "Custom command failed or invalid JSON.")
      }
    }
  }

  private func copyOnlyHandoff() {
    do {
      _ = try request.writeHandoffFiles(inspection: inspection, includeContent: includeContent)
      FinderActions.copy(currentPrompt)
      message = L("已写入任务包并复制指令（请求 ID：\(request.requestID)）。", "Wrote packet & copied prompt.")
      startWatcher()
    } catch {
      message = L("写入交接文件失败：", "Failed to write handoff packet: ") + error.localizedDescription
    }
  }

  private func launchDesktopHandoff() {
    copyOnlyHandoff()
    if let appPath = BatchJudgeRequest.desktopAppPath(for: desktopName) {
      NSWorkspace.shared.open(URL(fileURLWithPath: appPath))
    } else {
      message += L(" 未找到桌面应用，请手动切到 \(desktopName) 粘贴。", " App missing; paste manually.")
    }
  }

  private func startWatcher() {
    stopWatcher()
    watchingHandoff = true
    watcher = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
      tryLoadVerdictFile(silent: true)
    }
  }

  private func stopWatcher() {
    watcher?.invalidate()
    watcher = nil
    watchingHandoff = false
  }

  private func tryLoadVerdictFile(silent: Bool) {
    let verdictURL = BatchJudgeRequest.handoffDir.appendingPathComponent("latest-verdict.json")
    guard let raw = try? String(contentsOf: verdictURL, encoding: .utf8),
      !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      if !silent {
        message = L("尚未检测到回传文件 latest-verdict.json。", "No latest-verdict.json yet.")
      }
      return
    }
    if receive(raw, fromFile: true) {
      stopWatcher()
    } else if !silent {
      message = L("回传文件的 request_id 不匹配或 JSON 格式无效。", "Mismatched request_id or invalid JSON.")
    }
  }

  @discardableResult
  private func receive(_ raw: String, fromFile: Bool) -> Bool {
    guard
      let parsed = request.parseVerdicts(
        raw, agentName: activeAgentLabel, requireMatchingRequestID: fromFile)
    else {
      if !fromFile {
        message = L("未解析到有效 JSON 判断结果，请检查格式与编号。", "Invalid JSON verdict reply.")
      }
      return false
    }
    verdicts = parsed.verdicts
    summary = parsed.summary
    message = ""
    return true
  }
}
