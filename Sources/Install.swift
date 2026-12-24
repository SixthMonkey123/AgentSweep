import AppKit

func checkBundle(_ path: URL, id: String, executable: String) throws -> Int {
  let info = path.appendingPathComponent("Contents/Info.plist")
  guard (try path.resourceValues(forKeys: [.isSymbolicLinkKey])).isSymbolicLink != true,
    let values = try PropertyListSerialization.propertyList(
      from: Data(contentsOf: info),
      format: nil) as? [String: Any],
    values["CFBundleIdentifier"] as? String == id,
    values["CFBundleExecutable"] as? String == executable,
    let version = values["CFBundleVersion"] as? String,
    let build = Int(version.split(separator: ".").first ?? ""),
    fm.isExecutableFile(atPath: path.appendingPathComponent("Contents/MacOS/" + executable).path)
  else {
    throw UpgradeError(L("应用身份不符，已停止。", "Unexpected application identity. Stopped.") + path.path)
  }
  return build
}

func verifySignature(_ app: URL) throws {
  let process = Process()
  process.executableURL = url("/usr/bin/codesign")
  process.arguments = ["--verify", "--deep", "--strict", app.path]
  try process.run()
  process.waitUntilExit()
  guard process.terminationStatus == 0 else {
    throw UpgradeError("AgentSweep signature check failed")
  }
}

func swapIn(_ stage: URL, _ target: URL, replacing: Bool) throws {
  if !replacing {
    try fm.moveItem(at: stage, to: target)
    return
  }
  guard renamex_np(stage.path, target.path, UInt32(RENAME_SWAP)) == 0 else {
    throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
  }
}

func install(source: URL, target: URL, redundant: [URL]) throws {
  let build = try checkBundle(source, id: currentID, executable: "AgentSweep")
  let replacing = fm.fileExists(atPath: target.path)
  if replacing {
    let installed = try checkBundle(target, id: currentID, executable: "AgentSweep")
    guard build >= installed else {
      throw UpgradeError(L("已安装更新版本。", "A newer build is already installed."))
    }
  }
  for path in redundant {
    let version = try checkBundle(path, id: currentID, executable: "AgentSweep")
    guard version <= build, fm.isDeletableFile(atPath: path.path) else {
      throw UpgradeError(L("有更新版本或没有移除权限。", "Newer build or insufficient permission. ") + path.path)
    }
  }
  let oldApps = [home + "/Applications", "/Applications"]
    .map { url($0 + "/Agent 缓存助手.app") }.filter { fm.fileExists(atPath: $0.path) }
  for path in oldApps {
    _ = try checkBundle(path, id: legacyID, executable: "AgentCache")
    guard fm.isDeletableFile(atPath: path.path) else {
      throw UpgradeError(path.path + " · Permission denied")
    }
  }
  let parent = target.deletingLastPathComponent()
  try fm.createDirectory(at: parent, withIntermediateDirectories: true)
  let staging = parent.appendingPathComponent(".sweep-" + UUID().uuidString)
  try fm.createDirectory(
    at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
  let copy = staging.appendingPathComponent("AgentSweep.app")
  // Keep a previous build if recovery fails.
  var keepPrevious = false
  defer { if !keepPrevious { try? fm.removeItem(at: staging) } }
  try fm.copyItem(at: source, to: copy)
  try verifySignature(copy)
  for running in otherCopies() { running.terminate() }
  for _ in 0..<60 where !otherCopies().isEmpty {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
  }
  guard otherCopies().isEmpty else {
    throw UpgradeError(L("请在菜单栏退出旧版后重试。", "Quit running versions from the menu bar and retry."))
  }
  let lock = try lockState()
  try migrateAssistant(to: storeURL)
  if source.path != target.path {
    try swapIn(copy, target, replacing: replacing)
    keepPrevious = replacing
    do {
      try verifySignature(target)
      guard try checkBundle(target, id: currentID, executable: "AgentSweep") == build else {
        throw UpgradeError("Installed version mismatch")
      }
    } catch {
      if replacing {
        try swapIn(copy, target, replacing: true)
        keepPrevious = false
      } else {
        try fm.moveItem(at: target, to: copy)
      }
      throw error
    }
    if replacing {
      try fm.trashItem(at: copy, resultingItemURL: nil)
      keepPrevious = false
    }
  }
  for extra in redundant {
    let link = url(home + "/Desktop/AgentSweep.app")
    if (try? fm.destinationOfSymbolicLink(atPath: link.path)) == extra.path {
      try fm.removeItem(at: link)
      try fm.createSymbolicLink(at: link, withDestinationURL: target)
    }
    try fm.trashItem(at: extra, resultingItemURL: nil)
  }
  for old in oldApps {
    let link = url(home + "/Desktop/Agent 缓存助手.app")
    let replaceLink = (try? fm.destinationOfSymbolicLink(atPath: link.path)) == old.path
    try fm.trashItem(at: old, resultingItemURL: nil)
    if replaceLink {
      let newLink = url(home + "/Desktop/AgentSweep.app")
      if !fm.fileExists(atPath: newLink.path) {
        try fm.createSymbolicLink(at: newLink, withDestinationURL: target)
      }
      try fm.removeItem(at: link)
    }
  }
  // LaunchServices must start the installed binary even though this installer
  // has the same bundle identifier. Release the state lock before opening.
  close(lock)
  let launch = Process()
  launch.executableURL = url("/usr/bin/open")
  launch.arguments = ["-n", target.path]
  try launch.run()
}
