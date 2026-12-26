import Foundation
import SwiftUI

// ---------------------------------------------------------------------------
// 通用 Agent 反向调用与深度判断模型（支持任意 CLI / Ollama / 桌面 Agent / 自定义命令）
// ---------------------------------------------------------------------------

enum AIVerdictAction: String, Codable, CaseIterable {
  case delete, review, keep
  var label: String {
    switch self {
    case .delete: return L("AI 建议可删", "AI: Delete")
    case .review: return L("AI 建议核对", "AI: Review")
    case .keep: return L("AI 建议保留", "AI: Keep")
    }
  }
  var color: Color {
    switch self {
    case .delete: return sea
    case .review: return .orange
    case .keep: return .blue
    }
  }
}

struct AIVerdict: Identifiable, Equatable {
  let path: String
  let action: AIVerdictAction
  let reason: String
  let agent: String
  let time: Date
  var id: String { path }
}

private struct BatchVerdictResponse: Decodable {
  struct Item: Decodable {
    let id: Int
    let action: String
    let reason: String
  }
  let request_id: String?
  let summary: String?
  let items: [Item]
}

struct BatchJudgeRequest: Identifiable {
  let id = UUID()
  let requestID: String
  let mode: Int
  let modeLabel: String
  let rows: [ResultFile]
  let enabledAgents: [String]

  init(
    mode: Int,
    modeLabel: String,
    rows: [ResultFile],
    enabledAgents: [String],
    requestID: String = String(UUID().uuidString.prefix(8)).lowercased()
  ) {
    self.requestID = requestID
    self.mode = mode
    self.modeLabel = modeLabel
    self.rows = Array(rows.prefix(30))
    self.enabledAgents = enabledAgents
  }

  static var handoffDir: URL {
    URL(fileURLWithPath: home).appendingPathComponent(".agentsweep/handoff")
  }

  static let customCommandDefaultsKey = "AgentSweep.customAgentCommand"

  static var codexJSONSchema: [String: Any] {
    [
      "type": "object",
      "properties": [
        "summary": ["type": "string"],
        "items": [
          "type": "array",
          "items": [
            "type": "object",
            "properties": [
              "id": ["type": "integer"],
              "action": [
                "type": "string",
                "enum": ["delete", "review", "keep"],
              ],
              "reason": ["type": "string"],
            ],
            "required": ["id", "action", "reason"],
            "additionalProperties": false,
          ],
        ],
      ],
      "required": ["summary", "items"],
      "additionalProperties": false,
    ]
  }

  static func desktopAppPath(for agentName: String) -> String? {
    let map: [String: String] = [
      "WorkBuddy": "/Applications/WorkBuddy.app",
      "WorkBuddy AI": "/Applications/WorkBuddy AI.app",
      "Antigravity": "/Applications/Antigravity.app",
      "DeepSeek Harness": "/Applications/DeepSeek Harness.app",
      "豆包": "/Applications/Doubao.app",
      "Codex": "/Applications/ChatGPT.app",
    ]
    guard let p = map[agentName], fm.fileExists(atPath: p) else { return nil }
    return p
  }

  func buildPayloadJSON(
    inspection: PackageInspection?,
    includeContent: Bool = true,
    baseDir: URL = BatchJudgeRequest.handoffDir
  ) -> Data {
    let inspMap = Dictionary(
      uniqueKeysWithValues: (inspection?.items ?? []).map { ($0.path, $0) })
    let items: [[String: Any]] = rows.enumerated().map { idx, row in
      var dict: [String: Any] = [
        "id": idx + 1,
        "path": row.path,
        "name": url(row.path).lastPathComponent,
        "size_bytes": row.size,
        "size_label": bytes(row.size),
        "detail": row.detail,
        "group": row.group,
        "local_rule_tier": row.tier ?? "",
        "local_rule_advice": row.advice ?? "",
      ]
      if includeContent, let item = inspMap[row.path] {
        dict["kind"] = item.kind
        if let cnt = item.entry_count { dict["entry_count"] = cnt }
        if !item.entries.isEmpty { dict["entries"] = Array(item.entries.prefix(10)) }
        if !item.text_preview.isEmpty {
          dict["text_preview"] = String(
            item.text_preview.replacingOccurrences(of: "\n", with: " ").prefix(260))
        }
      }
      return dict
    }
    let payload: [String: Any] = [
      "request_id": requestID,
      "mode": mode,
      "mode_label": modeLabel,
      "verdict_file": baseDir.appendingPathComponent("latest-verdict.json").path,
      "items": items,
    ]
    return (try? JSONSerialization.data(
      withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])) ?? Data()
  }

  func buildPrompt(
    inspection: PackageInspection?,
    includeContent: Bool,
    includeFileCallback: Bool,
    baseDir: URL = BatchJudgeRequest.handoffDir
  ) -> String {
    let inspMap = Dictionary(
      uniqueKeysWithValues: (inspection?.items ?? []).map { ($0.path, $0) })
    let reviewFile = baseDir.appendingPathComponent("latest-review.json").path
    let verdictFile = baseDir.appendingPathComponent("latest-verdict.json").path
    var lines = [String]()
    lines.append(
      L(
        "你是 macOS 磁盘清理审查顾问。请对下面 AgentSweep 扫描出的 \(rows.count) 项文件/目录（来源：\(modeLabel)）进行深度判断，决定每项是「delete（可安全移入废纸篓）」、「review（需人工先核对内容或确认任务已结束）」还是「keep（建议保留）」。",
        "You are a macOS disk cleanup reviewer. Deeply evaluate these \(rows.count) items (mode: \(modeLabel)) and classify each as delete, review, or keep."))
    lines.append(
      L(
        "判断原则：\n1. 纯缓存、撤销快照（modify_backup_v2）、浏览器纯静态缓存（Cache / Code Cache / Service Worker/CacheStorage）、editor-sdk-backup、旧安装包（.dmg/.zip/.pkg）、构建临时目录、冗余副本优先标为 delete（不丢对话、记忆与登录态）；\n2. 历史对话记录（projects/*.jsonl、sessions/）删后会失去对应任务聊天过程但保留长期记忆 MEMORY.md，建议标为 review 并说明影响；\n3. 重复组（group>0）每组至少保留 1 份主版本（keep）；\n4. 核心记忆/数据库/登录态（MEMORY.md、memory/、workbuddy.db、auth/、Cookies、Local Storage、IndexedDB、活跃监测 data/）、微信 Containers/com.tencent.xinWeChat 以及顶层父目录（projects、workspace、~/WorkBuddy）必须标为 keep，严禁整目录删除；\n5. 不要自己执行删除，也不要信任本地初筛标签，请结合路径语义、命名与摘要独立思考。",
        "Guidelines: mark pure caches, undo snapshots (modify_backup_v2), browser static caches (Cache/Code Cache/CacheStorage), editor-sdk-backup, old installers, and redundant copies as delete; mark chat transcripts (projects/*.jsonl, sessions/) as review (drops chat log but keeps MEMORY.md); keep at least 1 item per duplicate group; always keep core memory/DB/auth/Cookies/WeChat Containers and top-level parent folders (projects, workspace, ~/WorkBuddy). Do NOT delete anything directly."))
    if includeFileCallback {
      lines.append(
        L(
          "\n【自动回传接口】\n请求包已保存在：\(reviewFile)\n如果你有写文件工具，请直接把最终 JSON 写入：\(verdictFile)（AgentSweep 正在监听并会自动加载），同时在对话里回复一份。",
          "\n[Auto-Callback]\nTask packet: \(reviewFile)\nIf you have file-write tools, write the final JSON directly to: \(verdictFile) so AgentSweep auto-loads it, and also print it in chat."))
    }
    lines.append(
      "\n请仅返回严格 JSON（request_id 务必保持为 \"\(requestID)\"）：\n{\"request_id\":\"\(requestID)\",\"summary\":\"一句总体中文建议\",\"items\":[{\"id\":1,\"action\":\"delete|review|keep\",\"reason\":\"一句具体中文理由\"}]}\n")
    for (idx, row) in rows.enumerated() {
      let name = url(row.path).lastPathComponent
      var block =
        "#\(idx + 1) \(name) | 大小=\(bytes(row.size)) | 组=\(row.group) | 路径=\(row.path) | 说明=\(row.detail)"
      if let t = row.tier, !t.isEmpty {
        block += " | 本地初筛=\(t)"
      }
      if includeContent, let item = inspMap[row.path] {
        if !item.entries.isEmpty {
          block += "\n  包内条目(\(item.entry_count ?? item.entries.count)): "
            + item.entries.prefix(6).joined(separator: ", ")
        }
        if !item.text_preview.isEmpty {
          let sn = item.text_preview.replacingOccurrences(of: "\n", with: " ").prefix(220)
          block += "\n  内容摘要: \(sn)"
        }
      }
      lines.append(block)
    }
    return lines.joined(separator: "\n")
  }

  func parseVerdicts(
    _ raw: String,
    agentName: String,
    requireMatchingRequestID: Bool = false
  ) -> (summary: String, verdicts: [String: AIVerdict])? {
    let jsonStr = extractJSONObject(raw)
    guard jsonStr.utf8.count <= 131_072,
      let resp = try? JSONDecoder().decode(BatchVerdictResponse.self, from: Data(jsonStr.utf8))
    else { return nil }
    if requireMatchingRequestID && resp.request_id != requestID {
      return nil
    }
    guard !resp.items.isEmpty else { return nil }
    let now = Date()
    var map = [String: AIVerdict]()
    for item in resp.items {
      guard (1...rows.count).contains(item.id),
        let action = AIVerdictAction(rawValue: item.action.lowercased())
      else { continue }
      let reason = item.reason.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !reason.isEmpty else { continue }
      let path = rows[item.id - 1].path
      map[path] = AIVerdict(
        path: path, action: action, reason: String(reason.prefix(360)), agent: agentName, time: now)
    }
    guard !map.isEmpty else { return nil }
    let summary = (resp.summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    return (summary, map)
  }

  @discardableResult
  func writeHandoffFiles(
    inspection: PackageInspection?,
    includeContent: Bool,
    baseDir: URL = BatchJudgeRequest.handoffDir
  ) throws -> (payloadURL: URL, promptURL: URL, verdictURL: URL) {
    try fm.createDirectory(at: baseDir, withIntermediateDirectories: true)
    try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: baseDir.path)
    let payloadURL = baseDir.appendingPathComponent("latest-review.json")
    let promptURL = baseDir.appendingPathComponent("latest-prompt.txt")
    let verdictURL = baseDir.appendingPathComponent("latest-verdict.json")
    let payloadData = buildPayloadJSON(
      inspection: inspection, includeContent: includeContent, baseDir: baseDir)
    let promptData = Data(
      buildPrompt(
        inspection: inspection, includeContent: includeContent, includeFileCallback: true,
        baseDir: baseDir
      ).utf8)
    try payloadData.write(to: payloadURL, options: .atomic)
    try promptData.write(to: promptURL, options: .atomic)
    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: payloadURL.path)
    try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: promptURL.path)
    // 清理上一轮遗留的 verdict 文件，避免误读旧判断
    if fm.fileExists(atPath: verdictURL.path) {
      let existing = (try? String(contentsOf: verdictURL, encoding: .utf8)) ?? ""
      if parseVerdicts(existing, agentName: "", requireMatchingRequestID: true) == nil {
        try? fm.removeItem(at: verdictURL)
      }
    }
    return (payloadURL, promptURL, verdictURL)
  }

  static func runCustomCommand(
    _ template: String,
    promptURL: URL,
    payloadURL: URL,
    verdictURL: URL,
    prompt: String,
    timeout: TimeInterval = 120
  ) async throws -> String {
    let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { throw CLIReviewFailure.unavailable }
    return try await Task.detached(priority: .userInitiated) {
      func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
      }
      let cmd = trimmed
        .replacingOccurrences(of: "{prompt_file}", with: shellQuote(promptURL.path))
        .replacingOccurrences(of: "{payload_file}", with: shellQuote(payloadURL.path))
        .replacingOccurrences(of: "{verdict_file}", with: shellQuote(verdictURL.path))
      let proc = Process()
      proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
      proc.arguments = ["-c", cmd]
      var env = ProcessInfo.processInfo.environment
      env["AGENTSWEEP_PROMPT_FILE"] = promptURL.path
      env["AGENTSWEEP_PAYLOAD_FILE"] = payloadURL.path
      env["AGENTSWEEP_VERDICT_FILE"] = verdictURL.path
      proc.environment = env
      let inPipe = Pipe()
      let outPipe = Pipe()
      proc.standardInput = inPipe
      proc.standardOutput = outPipe
      proc.standardError = FileHandle.nullDevice
      let done = DispatchSemaphore(value: 0)
      proc.terminationHandler = { _ in done.signal() }
      try proc.run()
      if let data = prompt.data(using: .utf8) {
        inPipe.fileHandleForWriting.write(data)
      }
      try? inPipe.fileHandleForWriting.close()
      if done.wait(timeout: .now() + timeout) == .timedOut {
        if proc.isRunning { proc.terminate() }
        if done.wait(timeout: .now() + 2) == .timedOut, proc.isRunning {
          kill(proc.processIdentifier, SIGKILL)
          proc.waitUntilExit()
        }
        throw CLIReviewFailure.timeout
      }
      let rawOut = outPipe.fileHandleForReading.readDataToEndOfFile()
      guard proc.terminationStatus == 0 else { throw CLIReviewFailure.failed }
      if let fromFile = try? String(contentsOf: verdictURL, encoding: .utf8),
        !fromFile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      {
        return extractJSONObject(fromFile)
      }
      return extractJSONObject(String(decoding: rawOut, as: UTF8.self))
    }.value
  }
}
