import AppKit
import Foundation

// Snapshots are in memory and limited to byte-verified groups returned by scan mode 1.
struct CopyStamp: Equatable {
  let device: dev_t
  let inode: ino_t
  let size: Int64
  let modified, modifiedNS, changed, changedNS: Int
  init?(_ s: stat) {
    guard s.st_mode & S_IFMT == S_IFREG, s.st_nlink == 1, s.st_uid == getuid(),
      s.st_flags & 0x4000_0000 == 0
    else { return nil }
    device = s.st_dev
    inode = s.st_ino
    size = s.st_size
    modified = s.st_mtimespec.tv_sec
    modifiedNS = s.st_mtimespec.tv_nsec
    changed = s.st_ctimespec.tv_sec
    changedNS = s.st_ctimespec.tv_nsec
  }
  static func read(_ p: String) -> CopyStamp? { metadata(p).flatMap(CopyStamp.init) }
}

struct CopyReview: Identifiable {
  struct Entry: Identifiable {
    let id: Int
    let file: ResultFile
    let stamp: CopyStamp?
    let writers: [String]
    var path: String { file.path }
    var copyName: Bool {
      match(
        url(path).deletingPathExtension().lastPathComponent.lowercased(),
        #"(副本|拷贝|copy|duplicate|\([0-9]+\))($|[ _.-])"#)
    }
  }
  let id = UUID()
  let entries: [Entry]
  let agents: [String]
  init?(rows: [ResultFile], enabled: [String], tasks: [RunInfo]) {
    guard let first = rows.first, rows.count > 1, first.group > 0,
      rows.allSatisfy({ $0.group == first.group && $0.size == first.size }),
      Set(rows.map(\.path)).count == rows.count
    else { return nil }
    agents = enabled
    let writes = Dictionary(
      grouping: tasks.flatMap { task in
        task.outputs.map { ($0, task.name) }
      }, by: { $0.0 })
    entries = rows.enumerated().map { i, file in
      Entry(
        id: i + 1, file: file, stamp: CopyStamp.read(file.path),
        writers: Set(writes[file.path, default: []].map { $0.1 }).sorted())
    }
  }

  // The only model input. Never interpolate names, paths or user-provided text.
  var prompt: String {
    let newest = entries.compactMap { $0.stamp?.modified }.max()
    let facts = entries.map { e in
      "#\(e.id) copy=\(e.copyName) newest=\(newest != nil && e.stamp?.modified == newest) agentWrite=\(!e.writers.isEmpty)"
    }.joined(separator: "\n")
    return L(
      "从本机已逐字节确认相同的文件中查找可能的原件。copy 表示名称像副本，newest 表示最近修改，agentWrite 表示有 Agent 写入记录。这些只是线索。建议保留一份并用一句中文说明理由，不确定时 keep 填 0。仅返回 JSON，格式为",
      "Find a likely original among byte-identical files. copy is a copy-like name, newest is most recently modified, agentWrite means a recorded agent write. These are hints only. Suggest one file to keep, or 0 if uncertain. Give a brief reason. Return only JSON shaped as"
    ) + " {\"keep\":1,\"reason\":\"…\"}\n" + facts
  }
  struct Advice: Decodable {
    let keep: Int
    let reason: String
  }
  func parse(_ answer: String) -> Advice? {
    CopyReview.checked(answer, ids: Set(entries.map(\.id)))
  }
  struct Search: Identifiable {
    let id = UUID()
    let agents: [String]
    let ids: Set<Int>
    let prompt: String
    init(rows: [ResultFile], enabled: [String], tasks: [RunInfo]) {
      agents = enabled
      let writes = Set(tasks.flatMap(\.outputs))
      let groups = Dictionary(grouping: rows, by: \.group).filter { $0.value.count > 1 }
      ids = Set(groups.keys)
      let candidates = groups.keys.sorted().map { id in
        let files = groups[id]!
        let redundant = Double(files[0].size) * Double(files.count - 1)
        let byAgent = files.contains { writes.contains($0.path) }
        let named = files.contains { Entry(id: 0, file: $0, stamp: nil, writers: []).copyName }
        return "#\(id) bytes=\(String(format:"%.0f",redundant)) copy=\(named) agentWrite=\(byAgent)"
      }
      prompt =
        L(
          "在本机字节相同的重复组中找出最值得优先复核的一组，优先考虑副本字节总量 bytes 大、标记为疑似副本 copy（并不表示文件名中一定有 copy 一词） 或有智能助手写入记录 agentWrite 的组。keep 填建议先检查的组号，无法判断填 0。一句中文说明理由。只回复 JSON",
          "Find one duplicate group to review first. Favor large redundant byte counts, copy-like names and recorded agent writes. Put the group ID in keep, or 0 if uncertain. Explain briefly. Only return JSON"
        ) + " {\"keep\":1,\"reason\":\"…\"}\n" + candidates.joined(separator: "\n")
    }
    func parse(_ text: String) -> Advice? { CopyReview.checked(text, ids: ids) }
  }
  private static func checked(_ answer: String, ids: Set<Int>) -> Advice? {
    guard answer.utf8.count < 8192,
      let a = try? JSONDecoder().decode(Advice.self, from: Data(answer.utf8)),
      a.keep == 0 || ids.contains(a.keep), (1...360).contains(a.reason.count),
      !a.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      a.reason.rangeOfCharacter(from: .controlCharacters) == nil
    else { return nil }
    return a
  }

  private func valid(_ e: Entry) -> Bool {
    let u = url(e.path)
    guard let mark = e.stamp, mark.size == e.file.size, safePath(e.path),
      !u.pathComponents.contains(where: {
        $0 == ".Trash" || $0 == ".Trashes" || $0.hasSuffix(".app")
      }),
      (try? u.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal) == true,
      CopyStamp.read(e.path) == mark
    else { return false }
    return true
  }
  private func openChecked(_ e: Entry) -> FileHandle? {
    guard valid(e) else { return nil }
    let fd = open(e.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
    guard fd >= 0 else { return nil }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    var s = stat()
    guard fstat(fd, &s) == 0, CopyStamp(s) == e.stamp else { return nil }
    return handle
  }
  private func identical(_ a: Entry, _ b: Entry) throws -> Bool {
    guard let x = openChecked(a), let y = openChecked(b) else { return false }
    defer {
      try? x.close()
      try? y.close()
    }
    var total: Int64 = 0
    while true {
      let n = 1024 * 1024
      let side = try x.read(upToCount: n)
      guard side == (try y.read(upToCount: n)) else { return false }
      guard let side, !side.isEmpty else { break }
      total += Int64(side.count)
    }
    return total == a.file.size && valid(a) && valid(b)
  }
  // No model response can supply paths or select entries. Fail closed on stale data.
  func move(_ selected: Set<Int>, recycle: (URL) throws -> Void) -> Set<Int> {
    guard !selected.isEmpty, selected.isSubset(of: Set(entries.map(\.id))),
      let keeper = entries.first(where: { !selected.contains($0.id) && valid($0) })
    else { return [] }
    var done = Set<Int>()
    for entry in entries where selected.contains(entry.id) {
      guard keeper.stamp != entry.stamp, (try? identical(keeper, entry)) == true else { continue }
      do {
        try recycle(url(entry.path))
        done.insert(entry.id)
      } catch { continue }
    }
    return done
  }
}

// Opt-in loopback only. No proxy, redirects, cookies, saved credentials or model pulls.
final class LocalReviewer: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
  static let endpoint = "http://127.0.0.1:11434/api/"
  private static func call(_ route: String, _ body: [String: Any]? = nil) async throws -> Data {
    let config = URLSessionConfiguration.ephemeral
    config.connectionProxyDictionary = [
      "HTTPEnable": 0, "HTTPSEnable": 0, "SOCKSEnable": 0,
      "ProxyAutoConfigEnable": 0, "ProxyAutoDiscoveryEnable": 0,
    ]
    config.urlCredentialStorage = nil
    config.httpCookieStorage = nil
    config.urlCache = nil
    let session = URLSession(configuration: config, delegate: LocalReviewer(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    var req = URLRequest(url: URL(string: endpoint + route)!, timeoutInterval: body == nil ? 3 : 90)
    if let body {
      req.httpMethod = "POST"
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      req.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let (data, response) = try await session.data(for: req)
    guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_048_576 else {
      throw URLError(.badServerResponse)
    }
    return data
  }
  static func models() async throws -> [String] {
    struct Tags: Decodable {
      struct Model: Decodable {
        let name: String
        let remote_host, remote_model: String?
      }
      let models: [Model]
    }
    let data = try await call("tags")
    return try JSONDecoder().decode(Tags.self, from: data).models.filter {
      $0.remote_host == nil && $0.remote_model == nil && !$0.name.lowercased().contains("cloud")
        && match($0.name, #"^[a-zA-Z0-9._:/-]{1,120}$"#)
    }.map(\.name)
  }
  static func ask(_ model: String, _ prompt: String) async throws -> String {
    guard try await models().contains(model) else { throw URLError(.resourceUnavailable) }
    struct Answer: Decodable { let response: String }
    let data = try await call(
      "generate",
      [
        "model": model, "prompt": prompt, "stream": false,
        "think": false, "format": "json", "options": ["temperature": 0, "num_predict": 256],
      ])
    return try JSONDecoder().decode(Answer.self, from: data).response
  }
}
