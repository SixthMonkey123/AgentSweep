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

struct DuplicateGuidance {
  let isKeeper: Bool
  let tier: AdviceTier
  let badge: String
  let reason: String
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
  let exactBytes: Bool
  init?(rows: [ResultFile], enabled: [String], tasks: [RunInfo], exactBytes: Bool = true) {
    guard let first = rows.first, rows.count > 1, first.group > 0,
      rows.allSatisfy({ $0.group == first.group && (!exactBytes || $0.size == first.size) }),
      Set(rows.map(\.path)).count == rows.count
    else { return nil }
    self.exactBytes = exactBytes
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

  static func localGuidance(for rows: [ResultFile], exactBytes: Bool) -> [String: DuplicateGuidance] {
    guard rows.count > 1 else { return [:] }
    let copyRegex = #"(副本|拷贝|copy|duplicate|bak|backup|old|旧版|草稿|draft|tmp|temp|\([0-9]+\)|（[0-9]+）)($|[ _.-])"#
    let finalRegex = #"(final|终稿|定稿|最终版|最新版)($|[ _.-])"#
    func modifiedTime(_ path: String) -> Int {
      if let stamp = CopyStamp.read(path) { return stamp.modified }
      let attrs = try? fm.attributesOfItem(atPath: path)
      return (attrs?[.modificationDate] as? Date).map { Int($0.timeIntervalSince1970) } ?? 0
    }
    let meta = rows.map { row -> (row: ResultFile, mtime: Int, isCopyName: Bool, isFinal: Bool, nameLen: Int) in
      let stem = url(row.path).deletingPathExtension().lastPathComponent.lowercased()
      return (
        row: row,
        mtime: modifiedTime(row.path),
        isCopyName: match(stem, copyRegex),
        isFinal: match(stem, finalRegex),
        nameLen: url(row.path).lastPathComponent.count
      )
    }
    let maxTime = meta.map(\.mtime).max() ?? 0
    let maxSize = meta.map { $0.row.size }.max() ?? 0
    func score(_ m: (row: ResultFile, mtime: Int, isCopyName: Bool, isFinal: Bool, nameLen: Int)) -> Int {
      var s = 0
      if m.isCopyName { s -= 40 }
      if m.row.path.contains("/Downloads/") || m.row.path.contains("/Desktop/")
        || m.row.path.contains("/tmp/") || m.row.path.contains("/temp/")
      {
        s -= 10
      }
      if m.isFinal { s += 15 }
      if maxTime > 0 && m.mtime == maxTime { s += 25 }
      if !exactBytes && maxSize > 0 && m.row.size == maxSize { s += 15 }
      return s
    }
    let ranked = meta.sorted { a, b in
      let sa = score(a)
      let sb = score(b)
      if sa != sb { return sa > sb }
      if a.mtime != b.mtime { return a.mtime > b.mtime }
      if !exactBytes && a.row.size != b.row.size { return a.row.size > b.row.size }
      if a.nameLen != b.nameLen { return a.nameLen < b.nameLen }
      return a.row.path < b.row.path
    }
    guard let keeper = ranked.first else { return [:] }
    var out = [String: DuplicateGuidance]()
    let keeperReason: String
    if exactBytes {
      keeperReason = keeper.isCopyName
        ? L("组内相对最新或名称更短，建议保留一份为主版本", "Newest or shortest copy; keep as primary.")
        : L("最新且无副本命名，建议保留为主版本", "Newest without copy markers; keep as primary.")
    } else {
      keeperReason = L("体积更完整或时间更新，建议优先保留为主版本", "More complete or newer; keep as primary.")
    }
    out[keeper.row.path] = DuplicateGuidance(
      isKeeper: true, tier: .keep, badge: L("建议保留", "Keep"), reason: keeperReason)
    for item in ranked.dropFirst() {
      let isIdentical = exactBytes
        || item.row.detail.contains("内容完全一致")
        || item.row.detail.contains("= bytes")
      if isIdentical {
        let reason = item.isCopyName
          ? L("与保留版本内容完全一致且含副本命名，可移入废纸篓", "Byte-identical with copy name; safe to trash.")
          : L("与保留版本内容完全一致，属于冗余副本，可移入废纸篓", "Byte-identical redundant copy; safe to trash.")
        out[item.row.path] = DuplicateGuidance(
          isKeeper: false, tier: .safe, badge: L("建议可删", "Safe to delete"), reason: reason)
      } else {
        let reason = L(
          "疑似较早或不同版本（非完全一致），建议点「复核」查看包内差异后再删",
          "Possibly older or different version; inspect contents before deleting.")
        out[item.row.path] = DuplicateGuidance(
          isKeeper: false, tier: .caution, badge: L("按需核对", "Check diff"), reason: reason)
      }
    }
    return out
  }

  var localGuidance: [String: DuplicateGuidance] {
    CopyReview.localGuidance(for: entries.map(\.file), exactBytes: exactBytes)
  }

  // The only model input. Never interpolate names, paths or user-provided text.
  var prompt: String {
    let newest = entries.compactMap { $0.stamp?.modified }.max()
    let folders = Dictionary(
      grouping: entries, by: { url($0.path).deletingLastPathComponent().path })
    let facts = entries.map { e in
      let sameFolder = (folders[url(e.path).deletingLastPathComponent().path]?.count ?? 0) > 1
      return
        "#\(e.id) copy=\(e.copyName) newest=\(newest != nil && e.stamp?.modified == newest) agentWrite=\(!e.writers.isEmpty) sameFolder=\(sameFolder)"
    }.joined(separator: "\n")
    return L(
      "从本机已逐字节确认相同的文件中查找可能的原件。copy 表示名称像副本，newest 表示最近修改，agentWrite 表示有 Agent 写入记录。sameFolder 表示同目录还有相同文件。写入记录和修改时间不能证明哪份是原件，跨目录时需考虑不同用途。仅使用下面的数据，不调用工具。建议保留一份并用一句中文说明理由，不确定时 keep 填 0。仅返回 JSON，格式为",
      "Find a likely original among byte-identical files. copy is a copy-like name, newest is most recently modified, agentWrite means a recorded agent write. sameFolder means another match in this folder. Different folders may serve different purposes. Dates and writes do not establish origin. Use only these facts and no tools. Suggest one file to keep, or 0 if uncertain. Give a brief reason. Return only JSON shaped as"
    ) + " {\"keep\":1,\"reason\":\"…\"}\n" + facts
  }

  // 包含文件名、包内目录清单、内容摘要及本地对比结论，供用户审阅确认后发给所选 Agent。
  func detailedPrompt(inspection: PackageInspection?) -> String {
    let newest = entries.compactMap { $0.stamp?.modified }.max()
    let infoByPath = Dictionary(
      uniqueKeysWithValues: (inspection?.items ?? []).map { ($0.path, $0) })
    var blocks = [String]()
    for e in entries {
      let fileURL = url(e.path)
      let name = fileURL.lastPathComponent
      let parent = fileURL.deletingLastPathComponent().lastPathComponent
      let mtime = e.stamp.map { dateLabel(Date(timeIntervalSince1970: Double($0.modified))) } ?? "-"
      var lines = [
        "#\(e.id) 名称=\(name) | 所在目录=\(parent) | 大小=\(bytes(e.file.size)) | 修改=\(mtime) | 疑似副本名=\(e.copyName) | 最新=\(newest != nil && e.stamp?.modified == newest) | Agent写入=\(!e.writers.isEmpty)"
      ]
      if let item = infoByPath[e.path] {
        lines.append("  类型=\(item.kind) | 条目数=\(item.entry_count.map(String.init) ?? "-") | SHA256=\(item.sha256.map { String($0.prefix(12)) } ?? "-")")
        if !item.entries.isEmpty {
          lines.append("  包内条目: " + item.entries.prefix(12).joined(separator: ", "))
        }
        if !item.text_preview.isEmpty {
          let snippet = item.text_preview.replacingOccurrences(of: "\n", with: " ").prefix(260)
          lines.append("  内容摘要: \(snippet)")
        }
      }
      blocks.append(lines.joined(separator: "\n"))
    }
    let header = exactBytes
      ? L(
        "请判断下面这组内容完全相同的文件中哪一份更适合作为原件保留：",
        "Determine which byte-identical file is the best original to keep:")
      : L(
        "请结合文件名、大小、修改时间、包内目录清单与内容摘要，判断下面这组疑似重复/多版本文件中哪一份最适合作为主版本保留，并简要说明其余版本差异：",
        "Compare filenames, sizes, timestamps, package entries, and content snippets to pick the best primary version to keep and note differences:")
    let comp = inspection?.comparison ?? ""
    return header
      + "\n"
      + (comp.isEmpty ? "" : "本地比对结论: \(comp)\n")
      + "不要调用任何工具，仅依据下方信息判断；不确定时 keep 填 0。仅返回 JSON，格式为 {\"keep\":1,\"reason\":\"一句中文理由\"}\n\n"
      + blocks.joined(separator: "\n\n")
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
    struct Candidate: Identifiable {
      let id: Int
      let copies: Int
      let extra: Int64
      let folders: Int
      let named: Bool
      let byAgent: Bool
      var fact: String {
        "#\(id) bytes=\(extra) copies=\(copies) folders=\(folders) copy=\(named) agentWrite=\(byAgent)"
      }
      var summary: String {
        let basic = L(
          "\(copies) 份副本 · \(bytes(extra)) · \(folders) 个目录",
          "\(copies) extra · \(bytes(extra)) · \(folders) folders")
        return basic + (named ? L(" · 疑似副本名", " · Copy name") : "")
          + (byAgent ? L(" · 有写入记录", " · Agent write") : "")
      }
    }
    let ranked: [Candidate]
    let ids: Set<Int>
    let prompt: String
    init(rows: [ResultFile], enabled: [String], tasks: [RunInfo]) {
      agents = enabled
      let writes = Set(tasks.flatMap(\.outputs))
      let groups = Dictionary(grouping: rows, by: \.group)
      ranked = groups.compactMap { id, files -> Candidate? in
        guard id > 0, files.count > 1, Set(files.map(\.path)).count == files.count else {
          return nil
        }
        let sortedSizes = files.map { max(0, $0.size) }.sorted(by: >)
        let extra = sortedSizes.dropFirst().reduce(Int64(0)) { acc, v in
          let (sum, overflow) = acc.addingReportingOverflow(v)
          return overflow ? acc : sum
        }
        return Candidate(
          id: id, copies: files.count - 1, extra: extra,
          folders: Set(files.map { url($0.path).deletingLastPathComponent().path }).count,
          named: files.contains { Entry(id: 0, file: $0, stamp: nil, writers: []).copyName },
          byAgent: files.contains { writes.contains($0.path) })
      }.sorted { $0.extra == $1.extra ? $0.id < $1.id : $0.extra > $1.extra }
      ids = Set(ranked.map(\.id))
      prompt =
        L(
          "从已核验的重复组中选一组优先复核。bytes 是保留一份后的副本总字节数，copies 是副本数，folders 是目录数。优先看体积大、同目录、有疑似副本名 copy 的组。agentWrite 仅代表有写入记录，不能证明可删。只依据下列数据，不调用工具。keep 填组号，不确定填 0。用一句中文解释，只回复 JSON",
          "Prioritize a verified group. bytes and copies exclude one retained file. folders counts directories. Favor large groups, a single folder and copy-like names. agentWrite does not imply safe removal. Use only these facts and no tools. Set keep to the group ID or 0 if unsure. Explain briefly. Only return JSON"
        ) + " {\"keep\":1,\"reason\":\"…\"}\n" + ranked.map(\.fact).joined(separator: "\n")
    }
    func parse(_ text: String) -> Advice? { CopyReview.checked(text, ids: ids) }
  }
  private static func checked(_ answer: String, ids: Set<Int>) -> Advice? {
    guard answer.utf8.count < 8192,
      let obj = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any],
      Set(obj.keys) == ["keep", "reason"],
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
      if exactBytes {
        guard keeper.stamp != entry.stamp, (try? identical(keeper, entry)) == true else { continue }
      } else {
        guard keeper.stamp != entry.stamp, valid(entry), valid(keeper) else { continue }
      }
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
  static func ask(_ model: String, _ prompt: String, numPredict: Int = 256) async throws -> String {
    guard try await models().contains(model) else { throw URLError(.resourceUnavailable) }
    struct Answer: Decodable { let response: String }
    let data = try await call(
      "generate",
      [
        "model": model, "prompt": prompt, "stream": false,
        "think": false, "format": "json",
        "options": ["temperature": 0, "num_predict": numPredict],
      ])
    return try JSONDecoder().decode(Answer.self, from: data).response
  }
}
