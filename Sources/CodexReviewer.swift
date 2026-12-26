import Foundation

// A separate, one-shot CLI invocation. No task hooks or App Server connection.
struct CodexReviewer {
  enum Failure: Error { case unavailable, tooLarge, timeout, failed, invalid }
  let executable: URL
  let home: URL
  let policy: URL
  static let limit = 64 * 1024
  static var installed: Self? {
    let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
    #if arch(arm64)
      let arch = "arm64"
      let target = "aarch64"
    #else
      let arch = "x64"
      let target = "x86_64"
    #endif
    let vendor =
      "node_modules/@openai/codex/node_modules/@openai/codex-darwin-\(arch)/vendor/\(target)-apple-darwin"
    let binaries =
      ["\(home.path)/.local/node/lib", "/opt/homebrew/lib", "/usr/local/lib"]
      .flatMap { ["\($0)/\(vendor)/bin/codex", "\($0)/\(vendor)/codex/codex"] }
      + [
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
        "/Applications/Codex.app/Contents/Resources/codex", "/opt/homebrew/bin/codex",
        "/usr/local/bin/codex", "\(home.path)/.local/bin/codex",
      ]
    guard let exe = binaries.first(where: FileManager.default.isExecutableFile(atPath:)),
      let policy = Bundle.main.url(forResource: "CodexReview", withExtension: "json")
    else { return nil }
    return Self(
      executable: URL(fileURLWithPath: exe).resolvingSymlinksInPath(), home: home, policy: policy)
  }

  // --ignore-user-config alone still discovers global AGENTS.md and skills on some releases.
  // This profile applies only to the child process. Never retry without it.
  private static let profile = """
    (version 1)
    (allow default)
    (deny file-read-data file-write* (subpath "/Users") (subpath "/Volumes") (subpath "/Network")
      (subpath (param "USER_HOME")) (subpath (param "CODEX_HOME"))
      (subpath "/private/tmp") (subpath "/private/var/folders"))
    (allow file-write-create (literal (param "CODEX_HOME")))
    (allow file-read-data (literal (param "CODEX_HOME")) (literal (param "AUTH")) (literal (param "CLI")))
    (allow file-read-data file-write* (literal (param "INSTALL_ID")) (subpath (param "WORK")))
    (deny process-exec)
    (allow process-exec (literal (param "CLI")))
    """

  func ask(_ prompt: String, schemaOverride: [String: Any]? = nil) async throws -> String {
    try await Task.detached(priority: .userInitiated) {
      try run(prompt, schemaOverride: schemaOverride)
    }.value
  }

  func run(
    _ prompt: String, schemaOverride: [String: Any]? = nil, timeout: TimeInterval = 90
  ) throws -> String {
    let fm = FileManager.default
    guard !prompt.isEmpty, prompt.utf8.count <= Self.limit else { throw Failure.tooLarge }
    let codex = home.appendingPathComponent(".codex")
    let auth = codex.appendingPathComponent("auth.json")
    guard fm.isReadableFile(atPath: auth.path),
      (try? auth.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
      let config = try JSONSerialization.jsonObject(with: Data(contentsOf: policy))
        as? [String: Any],
      var args = config["arguments"] as? [String], args.popLast() == "-",
      let defaultSchema = config["schema"] as? [String: Any]
    else { throw Failure.unavailable }
    let schema = schemaOverride ?? defaultSchema
    var path = Array(
      fm.temporaryDirectory.appendingPathComponent("AgentSweep.XXXXXX").path.utf8CString)
    guard mkdtemp(&path) != nil else { throw Failure.failed }
    let work = URL(fileURLWithPath: String(cString: path))
    defer { try? fm.removeItem(at: work) }
    let input = work.appendingPathComponent("request.txt")
    try Data(prompt.utf8).write(to: input)
    try JSONSerialization.data(withJSONObject: schema).write(
      to: work.appendingPathComponent("schema.json"))
    let handle = try FileHandle(forReadingFrom: input)
    defer { try? handle.close() }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
    func physical(_ u: URL) -> String {
      guard let p = realpath(u.path, nil) else { return u.path }
      defer { free(p) }
      return String(cString: p)
    }
    let fields = [
      "CLI": executable.path, "USER_HOME": home.path, "WORK": physical(work),
      "CODEX_HOME": physical(codex), "AUTH": physical(auth),
      "INSTALL_ID": physical(codex) + "/installation_id",
    ]
    let quoted = String(decoding: try JSONEncoder().encode(work.path), as: UTF8.self)
      .replacingOccurrences(of: "\\/", with: "/")
    args += ["-c", "sqlite_home=\(quoted)", "-c", "log_dir=\(quoted)", "-"]
    process.arguments =
      fields.flatMap { ["-D", "\($0.key)=\($0.value)"] }
      + ["-p", Self.profile, executable.path] + args
    process.environment = [
      "HOME": work.path, "CODEX_HOME": codex.path, "TMPDIR": work.path,
      "PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8",
    ]
    process.currentDirectoryURL = work
    process.standardInput = handle
    process.standardError = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    let done = DispatchSemaphore(value: 0)
    process.terminationHandler = { _ in done.signal() }
    try process.run()
    if done.wait(timeout: .now() + timeout) == .timedOut {
      if process.isRunning { process.terminate() }
      if done.wait(timeout: .now() + 2) == .timedOut, process.isRunning {
        kill(process.processIdentifier, SIGKILL)
        process.waitUntilExit()
      }
      throw Failure.timeout
    }
    guard process.terminationStatus == 0 else { throw Failure.failed }
    let answer = work.appendingPathComponent("answer.json")
    let values = try answer.resourceValues(forKeys: [
      .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
    ])
    let maxAnswerBytes = schemaOverride == nil ? 8192 : 65536
    guard values.isRegularFile == true, values.isSymbolicLink == false,
      let size = values.fileSize, (1..<maxAnswerBytes).contains(size)
    else { throw Failure.invalid }
    return try String(contentsOf: answer, encoding: .utf8)
  }
}
