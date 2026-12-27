import AppKit
import Foundation

// Self-contained fixtures. Model and real Trash/restore checks require explicit flags.
@main struct DuplicateTests {
  static func main() async throws {
    let base = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
      UUID().uuidString)
    try fm.createDirectory(at: base, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: base) }
    let original = base.appendingPathComponent("private-fixture.txt")
    let copy = base.appendingPathComponent("private-fixture copy.txt")
    let data = Data(repeating: 57, count: 1_048_592)
    try data.write(to: original)
    try data.write(to: copy)
    let rows = [original, copy].map {
      ResultFile(path: $0.path, detail: "SHA-256", size: Int64(data.count), group: 1)
    }
    let event = RunInfo(
      key: "test", source: "Codex", status: "ended", cwd: base.path, time: 1, start: 1,
      outputs: [copy.path], turn: "test", evidence: "hook")
    func group() -> CopyReview { CopyReview(rows: rows, enabled: ["Codex"], tasks: [event])! }
    let g = group()
    let search = CopyReview.Search(rows: rows, enabled: ["Codex"], tasks: [event])
    precondition(search.ids == [1] && !search.prompt.contains("fixture"))
    let other = ["/fake/a/file", "/fake/b/file", "/fake/b/file copy"].map {
      ResultFile(path: $0, detail: "SHA-256", size: Int64(data.count), group: 22)
    }
    let more = CopyReview.Search(rows: rows + other, enabled: [], tasks: [event])
    precondition(more.ranked.map(\.id) == [22, 1])
    precondition(more.ranked[0].folders == 2 && more.ranked[0].copies == 2)
    precondition(more.ranked[0].extra == Int64(data.count * 2) && more.ranked[0].named)
    precondition(more.ranked[1].byAgent && !more.prompt.contains("/fake"))
    precondition(g.prompt.contains("sameFolder=true"))
    precondition(g.parse(#"{"keep":1,"reason":"ok","delete":2}"#) == nil)
    precondition(search.parse(#"{"keep":2,"reason":"wrong group"}"#) == nil)
    precondition(search.parse(#"{"keep":1,"reason":"ok"}"#)?.keep == 1)
    precondition(g.entries[1].writers == ["Codex"])
    precondition(!g.prompt.contains("private-fixture") && !g.prompt.contains(base.path))
    precondition(g.prompt.contains("#2 copy=true") && g.prompt.contains("agentWrite=true"))
    precondition(g.parse(#"{"keep":2,"reason":"ok"}"#)?.keep == 2)
    for bad in [#"{"keep":9,"reason":"? "}"#, "not JSON", #"{"keep":1,"reason":""}"#] {
      precondition(g.parse(bad) == nil)
    }
    for ids: Set<Int> in [[], [0], [3], [1, 2]] {
      precondition(g.move(ids) { _ in fatalError("bad selection") }.isEmpty)
    }
    precondition(g.move([2]) { _ in throw CocoaError(.fileWriteUnknown) }.isEmpty)
    precondition(g.move([2]) { precondition($0.path == copy.path) } == [2])
    print(
      "PASS metadata, advice bounds, retain one, verified multi-block selection, recycle failure")
    if CommandLine.arguments.contains("--local-model") {
      let names = try await LocalReviewer.models()
      guard let name = names.first else { fatalError("No local model") }
      let picked = try await LocalReviewer.ask(name, search.prompt)
      guard let choice = search.parse(picked) else { fatalError("Invalid search reply") }
      print("PASS Ollama group search: ", choice.keep, choice.reason)
      let answer = try await LocalReviewer.ask(name, g.prompt)
      guard let advice = g.parse(answer) else { fatalError("No valid recommendation") }
      print("PASS Ollama \(name) • keeper \(advice.keep) • \(advice.reason)")
    }
    if CommandLine.arguments.contains("--trash-fixture") {
      var dest: NSURL?
      let moved = g.move([2]) { u in
        precondition(u.path == copy.path)
        try fm.trashItem(at: u, resultingItemURL: &dest)
      }
      precondition(
        moved == [2] && fm.fileExists(atPath: original.path) && !fm.fileExists(atPath: copy.path))
      try fm.moveItem(at: dest! as URL, to: copy)
      precondition((try? Data(contentsOf: copy)) == data)
      print("PASS system Trash and restore of one synthetic file")
    }
    let stale = group()
    var modified = data
    modified[modified.count - 1] = 0
    try modified.write(to: copy)
    func reject(_ g: CopyReview) {
      precondition(g.move([2]) { _ in fatalError("unexpected move") }.isEmpty)
    }
    reject(stale)
    reject(group())
    try data.write(to: copy)
    let outdated = group()
    try fm.removeItem(at: original)
    reject(outdated)
    try fm.createSymbolicLink(at: original, withDestinationURL: copy)
    reject(group())
    try fm.removeItem(at: original)
    try fm.linkItem(at: copy, to: original)
    reject(group())
    print("PASS edited, same-size unequal, missing keeper, symbolic link and hard link")

    // Test similar / non-exact-size duplicate review with package content inspection
    let v1 = base.appendingPathComponent("proposal_v1.txt")
    let v2 = base.appendingPathComponent("proposal_final.txt")
    try Data("first draft content".utf8).write(to: v1)
    try Data("final revised draft content longer".utf8).write(to: v2)
    let simRows = [
      ResultFile(path: v1.path, detail: "相似命名 80%", size: 19, group: 3),
      ResultFile(path: v2.path, detail: "基准", size: 34, group: 3),
    ]
    let simReview = CopyReview(rows: simRows, enabled: ["Codex"], tasks: [], exactBytes: false)!
    let insp = PackageInspection(
      items: [
        InspectedItem(
          path: v1.path, name: "proposal_v1.txt", size: 19, modified: 1, kind: "text",
          sha256: "aaa111222333", entry_count: nil, entries: [], text_preview: "first draft content"),
        InspectedItem(
          path: v2.path, name: "proposal_final.txt", size: 34, modified: 2, kind: "text",
          sha256: "bbb444555666", entry_count: nil, entries: [], text_preview: "final revised draft content longer"),
      ],
      comparison: "文本重合度约 68%"
    )
    let detailed = simReview.detailedPrompt(inspection: insp)
    precondition(detailed.contains("proposal_v1.txt") && detailed.contains("first draft content"))
    precondition(detailed.contains("文本重合度约 68%"))
    precondition(simReview.move([1, 2]) { _ in fatalError("must keep one") }.isEmpty)
    precondition(simReview.move([1]) { precondition($0.path == v1.path) } == [1])
    let exactGuide = g.localGuidance
    precondition(exactGuide[original.path]?.isKeeper == true && exactGuide[original.path]?.tier == .keep)
    precondition(exactGuide[copy.path]?.isKeeper == false && exactGuide[copy.path]?.tier == .safe)
    let simGuide = simReview.localGuidance
    precondition(simGuide[v2.path]?.isKeeper == true && simGuide[v2.path]?.tier == .keep)
    precondition(simGuide[v1.path]?.isKeeper == false && simGuide[v1.path]?.tier == .caution)
    let ws = Workspace()
    precondition(ws.folders.isEmpty && ws.scanRoots == [home])
    // Test universal Agent reverse-call payload, markdown parsing, request_id validation & handoff file callback
    let batchReq = BatchJudgeRequest(
      mode: 8, modeLabel: "长期未用", rows: simRows, enabledAgents: ["Codex"], requestID: "req12345")
    let payloadData = batchReq.buildPayloadJSON(inspection: insp)
    precondition(String(decoding: payloadData, as: UTF8.self).contains("req12345"))
    let fencedReply = """
      ```json
      {"request_id":"req12345","summary":"保留终稿，删除旧草稿","items":[{"id":1,"action":"delete","reason":"旧版草稿"},{"id":2,"action":"keep","reason":"终稿最完整"}]}
      ```
      """
    let parsed = batchReq.parseVerdicts(fencedReply, agentName: "Antigravity", requireMatchingRequestID: true)!
    precondition(parsed.summary == "保留终稿，删除旧草稿")
    precondition(parsed.verdicts[v1.path]?.action == .delete && parsed.verdicts[v2.path]?.action == .keep)
    let staleReply = """
      {"request_id":"old00000","summary":"stale","items":[{"id":1,"action":"delete","reason":"bad"}]}
      """
    precondition(batchReq.parseVerdicts(staleReply, agentName: "X", requireMatchingRequestID: true) == nil)
    let badIDReply = """
      {"request_id":"req12345","summary":"bad","items":[{"id":99,"action":"delete","reason":"out of range"}]}
      """
    precondition(batchReq.parseVerdicts(badIDReply, agentName: "X", requireMatchingRequestID: false) == nil)
    let handoffTmp = base.appendingPathComponent("handoff-test")
    let files = try batchReq.writeHandoffFiles(inspection: insp, includeContent: true, baseDir: handoffTmp)
    precondition(fm.fileExists(atPath: files.payloadURL.path) && fm.fileExists(atPath: files.promptURL.path))
    // More than a pipe buffer in both directions, without contacting a provider.
    let large = "{\"text\":\"" + String(repeating: "样本", count: 65536) + "\"}"
    let echoed = try await BatchJudgeRequest.runCustomCommand(
      "/bin/cat", promptURL: files.promptURL, payloadURL: files.payloadURL,
      verdictURL: files.verdictURL, prompt: large, timeout: 5)
    precondition(echoed == large)
    do {
      _ = try await BatchJudgeRequest.runCustomCommand(
        "exec /bin/sleep 3", promptURL: files.promptURL, payloadURL: files.payloadURL,
        verdictURL: files.verdictURL, prompt: large, timeout: 0.1)
      fatalError("Expected timeout with an unread prompt")
    } catch CLIReviewFailure.timeout {}
    try Data(fencedReply.utf8).write(to: files.verdictURL)
    let fromDisk = try String(contentsOf: files.verdictURL, encoding: .utf8)
    precondition(batchReq.parseVerdicts(fromDisk, agentName: "WorkBuddy", requireMatchingRequestID: true)?.verdicts.count == 2)
    // Test FileFilter category, extension, selected-only, and AI-override tier filtering
    let filterRows = [
      ResultFile(path: "/f/report.pdf", detail: "x", size: 100, group: 0, tier: "keep"),
      ResultFile(path: "/f/slide.pptx", detail: "x", size: 100, group: 0, tier: "caution"),
      ResultFile(path: "/f/shot.png", detail: "x", size: 100, group: 0),
      ResultFile(path: "/f/clip.mp4", detail: "x", size: 100, group: 0),
      ResultFile(path: "/f/app.dmg", detail: "x", size: 100, group: 0, tier: "safe"),
      ResultFile(path: "/f/run.jsonl", detail: "x", size: 100, group: 0),
      ResultFile(path: "/f/debug.log", detail: "临时/日志文件", size: 100, group: 0, tier: "safe"),
    ]
    precondition(FileFilter.category(for: filterRows[0]) == .doc)
    precondition(FileFilter.category(for: filterRows[2]) == .image)
    precondition(FileFilter.category(for: filterRows[3]) == .video)
    precondition(FileFilter.category(for: filterRows[4]) == .archive)
    precondition(FileFilter.category(for: filterRows[5]) == .code)
    precondition(FileFilter.category(for: filterRows[6]) == .logCache)
    let aiOverride = [
      "/f/report.pdf": AIVerdict(
        path: "/f/report.pdf", action: .delete, reason: "old copy", agent: "Codex", time: Date())
    ]
    let filteredAI = FileFilter.apply(
      rows: filterRows, onlySelected: true, selectedPaths: ["/f/report.pdf", "/f/slide.pptx"],
      tierFilter: "safe", categoryFilter: "doc", extFilter: "pdf",
      aiVerdicts: aiOverride, dupGuides: [:])
    precondition(filteredAI.map(\.path) == ["/f/report.pdf"])
    // Test surgical WorkBuddy deletion advice & AI prompt guidelines
    let projectsAdvice = DeletionAdvice.forRoot(Root(path: "/Users/u/.workbuddy/projects", title: "projects", kind: .watch))
    precondition(
      projectsAdvice.tier == .keep
        && (projectsAdvice.reason.contains("切勿整目录删") || projectsAdvice.reason.contains("old subdirs")))
    let wsAdvice = DeletionAdvice.forRoot(Root(path: "/Users/u/.workbuddy/workspace", title: "workspace", kind: .watch))
    precondition(wsAdvice.tier == .caution && wsAdvice.reason.contains("modify_backup_v2"))
    let backupAdvice = DeletionAdvice.forRoot(Root(path: "/Users/u/.workbuddy/editor-sdk-backup", title: "backup", kind: .watch))
    precondition(backupAdvice.tier == .caution)
    let promptText = batchReq.buildPrompt(inspection: insp, includeContent: false, includeFileCallback: false)
    precondition(promptText.contains("modify_backup_v2") && promptText.contains("MEMORY.md"))
    precondition(FilesView.protectedParentReason(home + "/.workbuddy/projects") != nil)
    precondition(FilesView.protectedParentReason(home + "/Library/Containers/com.tencent.xinWeChat") != nil)
    print("PASS similar-duplicate review, package-content prompt, local guidance, default full-disk scope, batch Agent reverse-call, composable FileFilter, surgical WorkBuddy guardrails, and non-exact move retaining one")
  }
}
