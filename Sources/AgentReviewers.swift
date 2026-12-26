import Foundation

// ---------------------------------------------------------------------------
// 本地文件包与内容摘要结构（调用 agentsweep-core inspect）
// ---------------------------------------------------------------------------

struct InspectedItem: Decodable, Identifiable {
  let path: String
  let name: String
  let size: Int64
  let modified: Int64
  let kind: String
  let sha256: String?
  let entry_count: Int?
  let entries: [String]
  let text_preview: String
  var id: String { path }
}

struct PackageInspection: Decodable {
  let items: [InspectedItem]
  let comparison: String
}

func runPackageInspect(paths: [String]) async -> PackageInspection? {
  guard !paths.isEmpty,
    let exec = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent(
      "agentsweep-core"),
    FileManager.default.isExecutableFile(atPath: exec.path)
  else { return nil }
  return await Task.detached(priority: .userInitiated) {
    let p = Process()
    p.executableURL = exec
    p.arguments = ["inspect"] + Array(paths.prefix(24))
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    p.standardInput = FileHandle.nullDevice
    do {
      try p.run()
      let data = pipe.fileHandleForReading.readDataToEndOfFile()
      p.waitUntilExit()
      guard p.terminationStatus == 0 else { return nil }
      return try? JSONDecoder().decode(PackageInspection.self, from: data)
    } catch {
      return nil
    }
  }.value
}

// ---------------------------------------------------------------------------
// 通用手动交接 Agent 名单（即便未开启任务回调，也允许用户选择交接）
// ---------------------------------------------------------------------------

func manualAgentOptions(enabled: [String]) -> [String] {
  let builtIn = ["Codex", "WorkBuddy", "WorkBuddy AI", "Antigravity", "DeepSeek Harness", "豆包"]
  var seen = Set<String>()
  var result = [String]()
  for raw in builtIn + enabled {
    let name = raw == "WorkBuddyAI" ? "WorkBuddy AI" : (raw == "DeepSeek" ? "DeepSeek Harness" : raw)
    if !name.isEmpty && seen.insert(name).inserted {
      result.append(name)
    }
  }
  return result
}

// ---------------------------------------------------------------------------
// 从任意模型回复文本中安全提取 JSON 对象（兼容 markdown 代码围栏）
// ---------------------------------------------------------------------------

func extractJSONObject(_ raw: String) -> String {
  let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
  if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") { return trimmed }
  if let start = trimmed.firstIndex(of: "{"),
    let end = trimmed.lastIndex(of: "}"),
    start < end
  {
    return String(trimmed[start...end])
  }
  return trimmed
}

// ---------------------------------------------------------------------------
// 额外 CLI Agent 直调封装（Claude Code CLI / Gemini CLI）
// ---------------------------------------------------------------------------

enum CLIReviewFailure: Error { case unavailable, tooLarge, timeout, failed }

private func runSandboxedCLI(
  executable: URL,
  args: [String],
  prompt: String,
  useStdin: Bool,
  timeout: TimeInterval = 90
) throws -> String {
  let fm = FileManager.default
  guard !prompt.isEmpty, prompt.utf8.count <= CodexReviewer.limit else {
    throw CLIReviewFailure.tooLarge
  }
  var pathBuf = Array(
    fm.temporaryDirectory.appendingPathComponent("AgentSweepCLI.XXXXXX").path.utf8CString)
  guard mkdtemp(&pathBuf) != nil else { throw CLIReviewFailure.failed }
  let work = URL(fileURLWithPath: String(cString: pathBuf))
  defer { try? fm.removeItem(at: work) }

  let home = fm.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
  let inputFile = work.appendingPathComponent("prompt.txt")
  try Data(prompt.utf8).write(to: inputFile)

  let outPipe = Pipe()
  let proc = Process()
  proc.executableURL = executable
  proc.arguments = args
  proc.currentDirectoryURL = work
  var env = ProcessInfo.processInfo.environment
  env["TMPDIR"] = work.path
  env["HOME"] = home.path
  proc.environment = env

  var stdinHandle: FileHandle?
  if useStdin {
    stdinHandle = try FileHandle(forReadingFrom: inputFile)
    proc.standardInput = stdinHandle
  } else {
    proc.standardInput = FileHandle.nullDevice
  }
  defer { try? stdinHandle?.close() }
  proc.standardOutput = outPipe
  proc.standardError = FileHandle.nullDevice

  let done = DispatchSemaphore(value: 0)
  proc.terminationHandler = { _ in done.signal() }
  try proc.run()

  if done.wait(timeout: .now() + timeout) == .timedOut {
    if proc.isRunning { proc.terminate() }
    if done.wait(timeout: .now() + 2) == .timedOut, proc.isRunning {
      kill(proc.processIdentifier, SIGKILL)
      proc.waitUntilExit()
    }
    throw CLIReviewFailure.timeout
  }
  let raw = outPipe.fileHandleForReading.readDataToEndOfFile()
  guard proc.terminationStatus == 0 else { throw CLIReviewFailure.failed }
  let text = String(decoding: raw, as: UTF8.self)
  return extractJSONObject(text)
}

struct ClaudeReviewer {
  let executable: URL
  static var installed: Self? {
    let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path
    let paths = [
      "\(home)/.local/bin/claude",
      "\(home)/.local/node/bin/claude",
      "/opt/homebrew/bin/claude",
      "/usr/local/bin/claude",
    ]
    guard let exe = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
      return nil
    }
    return Self(executable: URL(fileURLWithPath: exe).resolvingSymlinksInPath())
  }
  func ask(_ prompt: String) async throws -> String {
    try await Task.detached(priority: .userInitiated) {
      try runSandboxedCLI(
        executable: executable,
        args: ["--print", "--permission-mode", "plan", prompt],
        prompt: prompt,
        useStdin: false
      )
    }.value
  }
}

struct GeminiReviewer {
  let executable: URL
  static var installed: Self? {
    let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path
    let paths = [
      "\(home)/.local/bin/gemini",
      "\(home)/.local/node/bin/gemini",
      "/opt/homebrew/bin/gemini",
      "/usr/local/bin/gemini",
    ]
    guard let exe = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
      return nil
    }
    return Self(executable: URL(fileURLWithPath: exe).resolvingSymlinksInPath())
  }
  func ask(_ prompt: String) async throws -> String {
    try await Task.detached(priority: .userInitiated) {
      try runSandboxedCLI(
        executable: executable,
        args: ["-p", prompt],
        prompt: prompt,
        useStdin: false
      )
    }.value
  }
}
