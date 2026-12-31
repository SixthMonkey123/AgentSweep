import CoreServices
import CryptoKit
import Foundation

func spotlightLastUsed(_ path: String) -> Double {
  guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url(path) as CFURL),
    let date = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
  else { return 0 }
  return date.timeIntervalSince1970
}

private struct RecentOpensReply: Decodable {
  var paths: [String]?
}

func loadAgentRecentOpens(days: Int) -> Set<String> {
  guard let helper = Bundle.main.executableURL?.deletingLastPathComponent()
    .appendingPathComponent("agentsweep-core"),
    fm.isExecutableFile(atPath: helper.path)
  else { return [] }
  let p = Process()
  p.executableURL = helper
  p.arguments = ["recent-opens", String(max(1, days))]
  let pipe = Pipe()
  p.standardOutput = pipe
  p.standardError = FileHandle.nullDevice
  p.standardInput = FileHandle.nullDevice
  do {
    try p.run()
    let raw = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0,
      let reply = try? JSONDecoder().decode(RecentOpensReply.self, from: raw)
    else { return [] }
    return Set(reply.paths ?? [])
  } catch {
    return []
  }
}

struct Mark: Equatable {
  let inode: UInt64
  let size: Int64
  let time: Double
  let count: Int
  let hash: Data
  let safe: Bool
  var cacheSize: Int64 = 0
}
struct Item: Identifiable {
  let path: String, kind: Kind, title: String, mark: Mark
  var id: String { path }
  var ppt: Bool { kind == .slides || kind == .snapshots }
  var age: Double { Date().timeIntervalSince1970 - mark.time }
  var eligible: Bool {
    mark.safe && mark.size > 0 && age >= (ppt ? 1800 : kind == .logs ? 604800 : 86400)
  }
}
struct Row: Identifiable {
  let root: Root
  var cacheSize: Int64 = 0
  var size: Int64 = 0
  var count = 0
  var staleSize: Int64 = 0
  var staleCount = 0
  var options = [Item]()
  var repeatBytes: Int64 = 0
  var incomplete = false
  var id: String { root.path }
  var ready: Int64 { options.reduce(0) { $0 + $1.mark.size } }
}
struct Report {
  var rows = [Row]()
  var size: Int64 { rows.reduce(0) { $0 + $1.size } }
  var staleSize: Int64 { rows.reduce(0) { $0 + $1.staleSize } }
  var staleCount: Int { rows.reduce(0) { $0 + $1.staleCount } }
  var items: [Item] { rows.flatMap(\.options) }
  var ready: Int64 { rows.reduce(0) { $0 + $1.ready } }
}
func match(_ s: String, _ regex: String) -> Bool {
  s.range(of: regex, options: .regularExpression) != nil
}
func safePath(_ path: String) -> Bool {
  path.hasPrefix("/") && url(path).standardizedFileURL.resolvingSymlinksInPath().path == path
}
func metadata(_ path: String) -> stat? {
  var x = stat()
  guard lstat(path, &x) == 0 else { return nil }
  return x
}
// Walk normal files only. Metadata digest prevents clearing changed review entries.
// One ledger per scan across disjoint roots. Strict cleanup checks still reject
// hard links even when a particular link has contributed zero displayed bytes.
final class ScanLinks {
  private struct Key: Hashable { let volume: dev_t; let inode: ino_t }
  private var seen = Set<Key>()
  func first(_ file: stat) -> Bool {
    file.st_nlink < 2 || seen.insert(Key(volume: file.st_dev, inode: file.st_ino)).inserted
  }
}
func measureWithStale(
  _ path: String, _ kind: Kind, staleCutoff: Double, agentRecent: Set<String> = [],
  links: ScanLinks = ScanLinks(), classifyStorage: Bool = false, cacheTree: Bool = false
) -> (
  mark: Mark?, staleSize: Int64, staleCount: Int
) {
  guard let start = metadata(path), safePath(path) else { return (nil, 0, 0) }
  var size: Int64 = 0
  var staleSize: Int64 = 0
  var staleCount = 0
  var latest: Double = 0
  var n = 0
  var ok = true
  var h = SHA256()
  let strict = kind != .watch
  var cached: Int64 = 0
  func walk(_ p: String, cache: Bool) {
    guard let st = metadata(p), st.st_dev == start.st_dev else {
      ok = false
      return
    }
    let type = st.st_mode & S_IFMT
    guard type == S_IFREG || type == S_IFDIR else {
      ok = false
      return
    }
    let t = Double(st.st_mtimespec.tv_sec) + Double(st.st_mtimespec.tv_nsec) / 1e9
    let atime = Double(st.st_atimespec.tv_sec) + Double(st.st_atimespec.tv_nsec) / 1e9
    latest = max(t, latest)
    if strict {
      if st.st_uid != getuid() || (type == S_IFREG && st.st_nlink > 1) { ok = false }
      h.update(
        data: Data(
          "\(p.utf8.count):\(p)|\(st.st_ino)|\(st.st_size)|\(t)|\(st.st_ctimespec.tv_sec)|\(st.st_ctimespec.tv_nsec)"
            .utf8))
    }
    if type == S_IFDIR {
      if p.utf8.count > 3500 || p.split(separator: "/").count > 128 {
        ok = false
        return
      }
      guard let files = try? fm.contentsOfDirectory(atPath: p) else {
        ok = false
        return
      }
      if strict
        && !Set(files).isDisjoint(with: [
          ".git", "SKILL.md", "AGENTS.md", "Cookies", "Login Data", "sessions", "Local Storage",
          "IndexedDB", "config.toml", "auth.json",
        ])
      {
        ok = false
      }
      // Classify by directory components, not by substrings in filenames.
      let inCache = cache || (classifyStorage && CommonApp.cacheNames.contains(url(p).lastPathComponent.lowercased()))
      for file in files.sorted() { walk(p + "/" + file, cache: inCache) }
    } else {
      if kind == .cache
        && match(
          p.lowercased(),
          "[.](pptx?|docx?|xlsx?|pdf|key|pages|numbers|mov|mp4|md|sqlite|pem|keychain|csv)$")
      {
        ok = false
      }
      guard links.first(st) else { return }
      let fileBytes = Int64(st.st_blocks) * 512
      n += 1
      size += fileBytes
      if cache { cached += fileBytes }
      if staleCutoff > 0 && max(t, atime) < staleCutoff && !agentRecent.contains(p) {
        if fileBytes < 10_000_000 || spotlightLastUsed(p) < staleCutoff {
          staleSize += fileBytes
          staleCount += 1
        }
      }
    }
  }
  walk(path, cache: cacheTree)
  return (
    Mark(
      inode: UInt64(start.st_ino), size: size, time: latest, count: n, hash: Data(h.finalize()),
      safe: ok, cacheSize: cached),
    staleSize,
    staleCount
  )
}
func measure(_ path: String, _ kind: Kind) -> Mark? {
  measureWithStale(path, kind, staleCutoff: 0).mark
}
func slideFormat(_ p: String) -> Bool {
  guard Set(kids(p)) == ["data.tmp", "images"],
    metadata(p + "/data.tmp").map({ $0.st_mode & S_IFMT == S_IFREG }) == true,
    safePath(p + "/images"), isDir(p + "/images")
  else { return false }
  return kids(p + "/images").allSatisfy {
    match($0, "^[A-Fa-f0-9]{40}[.][A-Za-z0-9]{1,10}$")
      && metadata(p + "/images/" + $0).map { $0.st_mode & S_IFMT == S_IFREG } == true
  }
}
func scanRoot(_ r: Root, staleCutoff: Double = 0, agentRecent: Set<String> = [], links: ScanLinks = ScanLinks()) -> Row {
  var row = Row(root: r)
  guard isDir(r.path) else { return row }
  guard safePath(r.path) else {
    row.incomplete = true
    return row
  }
  func account(_ p: String, _ type: Kind) {
    let res = measureWithStale(p, type, staleCutoff: staleCutoff, agentRecent: agentRecent, links: links,
                               classifyStorage: r.appStorage, cacheTree: r.cacheTree)
    guard let m = res.mark else {
      row.incomplete = true
      return
    }
    row.size += m.size
    row.cacheSize += m.cacheSize
    row.count += m.count
    row.staleSize += res.staleSize
    row.staleCount += res.staleCount
    if !m.safe { row.incomplete = true }
    if type != .watch && m.safe && m.size > 0 {
      row.options.append(Item(path: p, kind: type, title: r.title, mark: m))
    }
  }
  switch r.kind {
  case .cache, .watch: account(r.path, r.kind)
  case .logs:
    for name in kids(r.path) {
      let p = r.path + "/" + name
      let file = metadata(p).map { $0.st_mode & S_IFMT == S_IFREG } == true
      account(p, file && match(name, "^[^/]+[.]log([.][0-9]+)?$") ? .logs : .watch)
    }
  case .snapshots, .slides:
    var seen = Set<String>()
    let dirs = r.kind == .slides ? kids(r.path).map { r.path + "/" + $0 } : [r.path]
    for dir in dirs {
      if r.kind == .slides
        && (!match(url(dir).lastPathComponent, "^[0-9]+$") || !safePath(dir) || !isDir(dir))
      {
        account(dir, .watch)
        continue
      }
      for name in kids(dir) {
        let p = dir + "/" + name
        if r.kind == .snapshots && match(name, "^[0-9a-f]{64}[.]pptx$")
          && metadata(p).map({ $0.st_mode & S_IFMT == S_IFREG }) == true
        {
          account(p, .snapshots)
        } else if r.kind == .slides && match(name, "^[a-f0-9]{32}$") && safePath(p)
          && slideFormat(p)
        {
          account(p, .slides)
          for file in kids(p + "/images") {
            guard let st = metadata(p + "/images/" + file) else { continue }
            let key = file.lowercased() + "-" + String(st.st_size)
            if !seen.insert(key).inserted { row.repeatBytes += Int64(st.st_blocks) * 512 }
          }
        } else {
          account(p, .watch)
        }
      }
    }
    row.options.sort { $0.mark.time > $1.mark.time }
    if r.kind == .slides {
      row.options = olderSlides(row.options)
    } else {
      row.options = Array(row.options.dropFirst(2))
    }
  }
  row.options = row.options.filter(\.eligible)
  return row
}
func scan(_ agents: [Agent], staleDays: Int = 30) -> [String: Report] {
  let cutoff = Date().timeIntervalSince1970 - Double(max(1, staleDays)) * 86_400
  let agentRecent = loadAgentRecentOpens(days: staleDays)
  var map = [String: Report]()
  let links = ScanLinks()
  for a in agents {
    let rows = roots(a).map { scanRoot($0, staleCutoff: cutoff, agentRecent: agentRecent, links: links) }
      .sorted { $0.size > $1.size }
    map[a.id] = Report(rows: rows)
  }
  return map
}
func freeSpace() -> Int64 {
  (try? fm.attributesOfFileSystem(forPath: home)[.systemFreeSize] as? NSNumber)?.int64Value ?? -1
}

struct Outcome {
  var count = 0, skipped = 0
  var size: Int64 = 0
  var error = ""
  var trashPaths = [String]()
}
// Fail closed if process inspection is unavailable.
func openPaths() -> Set<String>? {
  let task = Process()
  let pipe = Pipe()
  task.executableURL = url("/usr/sbin/lsof")
  task.arguments = ["-nP", "-F0n", "-u", String(getuid())]
  task.standardOutput = pipe
  task.standardError = FileHandle.nullDevice
  do { try task.run() } catch { return nil }
  let data = pipe.fileHandleForReading.readDataToEndOfFile()
  task.waitUntilExit()
  guard task.terminationStatus == 0, !data.isEmpty else { return nil }
  var paths = Set<String>()
  for part in String(decoding: data, as: UTF8.self).split(separator: "\0")
  where part.hasPrefix("n/") {
    let p = String(part.dropFirst())
    if p.hasPrefix("/var/") { paths.insert("/private" + p) }
    paths.insert(p)
  }
  return paths.isEmpty ? nil : paths
}
func clean(
  _ a: Agent, _ selected: [Item], automatic: Bool, original: String?, permanent: Bool = false
) -> Outcome {
  var out = Outcome()
  guard a.builtIn, let base = defaults.first(where: { $0.id == a.id }), !selected.isEmpty,
    !automatic || (!permanent && a.mode == 2 && a.id != shared)
  else { return out }
  let fresh = scan([base])[a.id]?.items ?? []
  guard let opened = openPaths() else {
    out.error = L("无法检查文件占用，已跳过清理", "Unable to check open files. Cleanup skipped.")
    return out
  }
  for item in selected {
    let p = item.path
    guard !automatic || !item.ppt,
      fresh.contains(where: { $0.path == p && $0.kind == item.kind && $0.mark == item.mark }),
      !opened.contains(where: { $0 == p || $0.hasPrefix(p + "/") }),
      item.kind != .snapshots || savedCopyMatches(item, original),
      let now = measure(p, item.kind), now == item.mark, now.safe,
      !DispatchQueue.main.sync(execute: { base.running })
    else {
      out.skipped += 1
      continue
    }
    do {
      if permanent {
        try fm.removeItem(at: url(p))
      } else {
        var destination: NSURL?
        try fm.trashItem(at: url(p), resultingItemURL: &destination)
        if let path = destination?.path { out.trashPaths.append(path) }
      }
      out.size += now.size
      out.count += 1
    } catch {
      out.error = error.localizedDescription
      out.skipped += 1
    }
  }
  return out
}
