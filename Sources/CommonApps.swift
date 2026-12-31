import Foundation

// Exact bundle identifiers and app-owned locations. Never enumerate the user's
// Documents, Downloads, cloud sync roots or all containers to guess ownership.
struct CommonApp: Decodable {
  let name: String
  let ids, mac: [String]
  let library: [String]?
  let zh: String?

  static let all: [CommonApp] = {
    guard let file = Bundle.main.url(forResource: "CommonApps", withExtension: "json"),
          let data = try? Data(contentsOf: file),
          let apps = try? JSONDecoder().decode([CommonApp].self, from: data)
    else { return [] }
    return apps
  }()
  private static let index = Dictionary(all.flatMap { app in
    app.ids.map { ($0.lowercased(), app) }
  }, uniquingKeysWith: { first, _ in first })

  static func lookup(_ id: String) -> CommonApp? { index[id.lowercased()] }
  var label: String { L(zh ?? name, name == "Code" ? "Visual Studio Code" : name) }
  static let cacheNames: Set<String> = [
    "cache", "caches", "cache2", "cachestorage", "code cache", "codecache",
    "gpucache", "cacheddata", "shadercache", "grshadercache", "graphitedawncache",
    "dawnwebgpucache", "dawngraphitecache", "media cache", "media cache files",
    "diskcache", "imagecache", "webcache", "htmlcache", "appcache", "deriveddata"
  ]
  static func locations(for agent: Agent, userHome: String = home) -> [Root] {
    guard !agent.builtIn, !agent.app.isEmpty, VideoEditor(bundleID: agent.id) == nil,
          agent.id.range(of: "^[a-zA-Z0-9_-]+([.][a-zA-Z0-9_-]+)+$", options: .regularExpression) != nil
    else { return [] }
    let definition = lookup(agent.id)
    let library = userHome + "/Library/"
    let data = L("应用存储", "App storage")
    let cache = L("应用缓存", "App cache")
    let logs = L("应用日志", "App logs")
    var result = [Root]()
    var visited = Set<String>()
    func append(_ suffix: String, _ title: String) {
      guard suffix.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({
        !$0.isEmpty && $0 != "." && $0 != ".."
      }) else { return }
      let path = library + suffix
      guard visited.insert(path.lowercased()).inserted, isDir(path), safePath(path) else { return }
      let leaf = url(path).lastPathComponent
      let isCache = title == cache || cacheNames.contains(leaf.lowercased())
      result.append(Root(path: path, title: (isCache ? cache : title) + " · " + leaf,
                         kind: .watch, appStorage: true, cacheTree: isCache))
    }
    var names = definition?.mac ?? []
    names.append(agent.id)
    // For uncatalogued apps use only identities confirmed by the selected bundle.
    // Executable names like "Electron" and broad vendor directories are ambiguous.
    if definition == nil, let bundle = Bundle(path: agent.app), bundle.bundleIdentifier == agent.id {
      let blocked = ["electron", "google", "microsoft", "adobe", "apple", "tencent", "cloudstorage", "clouddocs", "mozilla", "docker", "shared", "default", "application support"]
      for candidate in [url(agent.app).deletingPathExtension().lastPathComponent,
                        bundle.object(forInfoDictionaryKey: "CFBundleName") as? String,
                        bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String].compactMap({ $0 }) {
        if candidate.count >= 2 && !candidate.hasPrefix(".") && !candidate.contains("/")
            && !blocked.contains(candidate.lowercased()) { names.append(candidate) }
      }
    }
    for name in names {
      append("Application Support/" + name, data)
      append("Caches/" + name, cache)
      append("Logs/" + name, logs)
    }
    append("WebKit/" + agent.id, data)
    append("HTTPStorages/" + agent.id, data)
    for relative in definition?.library ?? [] { append(relative, data) }
    let box = "Containers/" + agent.id + "/Data/Library/"
    append(box + "Caches", cache)
    append(box + "Application Support", data)
    append(box + "WebKit", data)
    append(box + "HTTPStorages", data)
    append(box + "Logs", logs)
    // Some macOS apps expose a real Documents directory, others link to ~/Documents.
    // Only take named, app-specific subfolders and never follow a redirect.
    if agent.id.lowercased() == "com.tencent.xinwechat" {
      for folder in ["xwechat_files", "WeChat Files"] {
        append("Containers/" + agent.id + "/Data/Documents/" + folder, data)
      }
    }
    return result
  }
}
