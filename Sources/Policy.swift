import AppKit
import CryptoKit
import Foundation

let chinese = Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true
func L(_ zh: String, _ en: String) -> String { chinese ? zh : en }

// Rules never supply paths to the cleanup plan.
struct WatchRule: Decodable {
  let id: String
  let name: String
  let app: String
  let folders: [String]
  let limitGB: Int
  func agent() -> Agent? {
    guard match(id, "^[A-Za-z0-9_-]+([.][A-Za-z0-9_-]+)+$"),
      !defaults.contains(where: { $0.id.lowercased() == id.lowercased() }),
      id != Bundle.main.bundleIdentifier,
      (1...100).contains(limitGB), (1...16).contains(folders.count),
      !name.isEmpty, name.count <= 60, app.hasSuffix(".app"), !app.contains("/"),
      !app.hasPrefix("."), !app.contains("..")
    else { return nil }
    let paths = folders.compactMap { value -> String? in
      let parts = value.components(separatedBy: "/")
      guard value.count <= 180, parts.count >= 3,
        value.hasPrefix("Library/Caches/") || value.hasPrefix("Library/Logs/"),
        parts.allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") && match($0, "^[a-zA-Z0-9_@ .-]+$") })
      else { return nil }
      return home + "/" + value
    }
    guard paths.count == folders.count else { return nil }
    let appPath = ["/Applications/", home + "/Applications/"].map { $0 + app }.first {
      Bundle(path: $0)?.bundleIdentifier == id
    }
    guard let path = appPath else { return nil }
    return Agent(
      id: id, name: name, app: path, limit: limitGB, mode: 0, extra: paths, builtIn: false)
  }
}
func communityAgents() -> [Agent] {
  guard let base = Bundle.main.resourceURL?.appendingPathComponent("Rules") else { return [] }
  return kids(base.path).sorted().compactMap { file in
    guard file.hasSuffix(".json"),
      let raw = try? Data(contentsOf: base.appendingPathComponent(file)),
      raw.count < 16384, let rule = try? JSONDecoder().decode(WatchRule.self, from: raw)
    else { return nil }
    return rule.agent()
  }
}

// Different decks may share a process and media. Keep two versions for each
// distinct media set in each session. Orphaned snapshots require a byte-identical
// saved copy outside the temporary directory, selected by the user for this run.
func slideGroup(_ item: Item) -> String {
  let session = url(item.path).deletingLastPathComponent().path
  let listing = kids(item.path + "/images").sorted().joined(separator: "\n")
  return session + "/"
    + SHA256.hash(data: Data(listing.utf8)).map { String(format: "%02x", $0) }.joined()
}
func olderSlides(_ list: [Item]) -> [Item] {
  let groups = Dictionary(grouping: list, by: slideGroup)
  return groups.values.flatMap { group -> [Item] in
    let ordered = group.sorted { $0.mark.time > $1.mark.time }
    guard ordered.count > 2 else { return [] }
    let cutoff = ordered[1].mark.time
    return ordered.filter { $0.mark.time < cutoff }
  }.sorted { $0.mark.time > $1.mark.time }
}
func digestFile(_ path: String) -> String? {
  guard safePath(path), let file = try? FileHandle(forReadingFrom: url(path)) else { return nil }
  defer { try? file.close() }
  var hash = SHA256()
  do {
    while let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty {
      hash.update(data: chunk)
    }
  } catch { return nil }
  return hash.finalize().map { String(format: "%02x", $0) }.joined()
}
func savedCopyMatches(_ item: Item, _ original: String?) -> Bool {
  guard let p = original, p.lowercased().hasSuffix(".pptx"), !p.hasPrefix(tempRoot + "/"),
    let st = metadata(p), st.st_mode & S_IFMT == S_IFREG,
    st.st_ino != item.mark.inode, st.st_size == metadata(item.path)?.st_size,
    let a = digestFile(p), a == url(item.path).deletingPathExtension().lastPathComponent,
    digestFile(item.path) == a
  else { return false }
  return true
}
