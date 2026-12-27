import Foundation
@main struct DeepReviewTests {
  static func main() throws {
    precondition(DiskSignal.level(3*GB-1,499_999_999)==0)
    precondition(DiskSignal.level(3*GB,0)==1 && DiskSignal.level(0,500_000_000)==1)
    precondition(DiskSignal.level(5*GB,0)==2)
    precondition(DeepReport.active("Codex","/applications/chatgpt.app/contents/macos/chatgpt\n"))
    precondition(!DeepReport.active("WorkBuddy","/applications/workbuddy ai.app/contents/macos/workbuddy ai\n"))
    let packaged = CommandLine.arguments.contains("--packaged")
    let b = packaged ? (ProcessInfo.processInfo.environment["HOME"] ?? "") : tempRoot + "/review-test-" + UUID().uuidString
    let prefix = (packaged ? fm.currentDirectoryPath + "/.build" : tempRoot) + "/review-test-"
    precondition(b.hasPrefix(prefix) && UUID(uuidString:String(b.dropFirst(prefix.count))) != nil)
    try fm.createDirectory(atPath:b,withIntermediateDirectories:false)
    defer { try? fm.removeItem(atPath:b) }
    let root = b + "/.workbuddy/projects/id/tool-results"
    try fm.createDirectory(atPath:root,withIntermediateDirectories:true)
    let p = root + "/test.txt"
    try Data("sample".utf8).write(to:url(p))
    let st = metadata(p)!
    let mt = Int64(st.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(st.st_mtimespec.tv_nsec)
    let stamp = "\(st.st_dev):\(st.st_ino):\(st.st_size):\(mt):\(st.st_ctimespec.tv_sec):\(st.st_ctimespec.tv_nsec)"
    func report(_ kind:String, _ stamp:String) -> DeepReport {
      DeepReport(groups:[DeepGroup(app:"WorkBuddy",kind:kind,root:root,
        entries:[DeepItem(path:p,stamp:stamp,size:4096,latest:0,count:1)])],skipped:0,limited:false)
    }
    let r = report("tools",stamp)
    let future = Date().timeIntervalSince1970+10000
    func blocked(_ original:DeepReport,_ live:DeepReport,_ open:Set<String>,_ ps:String,_ age:Double) throws {
      _ = try original.transfer([p],offline:false,tools:true,live:live,base:b,opened:open,cutoff:age,processes:{ps}){_ in fatalError()}
      precondition(fm.fileExists(atPath:p))
    }
    let recovery=report("recovery",stamp), offline=report("offline",stamp)
    try blocked(recovery,recovery,[],"",future)
    try blocked(offline,offline,[],"",future)
    try blocked(r,r,[],"/applications/workbuddy.app/contents/macos/workbuddy\n",future)
    try blocked(r,r,[p],"",future)
    try blocked(r,r,[],"",0)
    try blocked(r,report("tools","changed"),[],"",future)
    _ = try r.transfer([p],offline:false,live:r,base:b,opened:[],cutoff:future,processes:{""}){_ in fatalError()}
    precondition(fm.fileExists(atPath:p))
    var called = false
    _ = try r.transfer([p],offline:false,tools:true,live:r,base:b,opened:[],cutoff:future,processes:{""}){ stage in
      precondition(!fm.fileExists(atPath:p))
      let stored = try Data(contentsOf:stage.appendingPathComponent("Home_.workbuddy/projects/id/tool-results/test.txt"))
      precondition(stored == Data("sample".utf8))
      let recorded = try JSONDecoder().decode([[String:String]].self,from:Data(contentsOf:stage.appendingPathComponent("restore.json")))
      precondition(recorded.first?["original"]==p)
      called = true
      throw CocoaError(.fileWriteUnknown)
    }
    precondition(called && fm.fileExists(atPath:p))
    try Data("changed".utf8).write(to:url(p))
    try blocked(r,r,[],"",future)
    if packaged {
      let leaf = b + "/.workbuddy/app/session/Partitions/wb-webview-test-browser-preview/Service Worker/CacheStorage"
      try fm.createDirectory(atPath:leaf, withIntermediateDirectories:true)
      let blob = leaf + "/blob"
      try Data("test".utf8).write(to:url(blob))
      let fresh = try DeepReport.load()
      precondition(fresh.groups.count==1 && fresh.groups.first?.kind=="offline")
      let sample = fresh.groups[0].entries[0]
      precondition(sample.path==leaf)
      _ = try fresh.transfer([leaf],offline:false,live:fresh,base:b,opened:[],cutoff:0,processes:{""}) { _ in fatalError() }
      _ = try fresh.transfer([leaf],offline:true,live:fresh,base:b,opened:[blob],cutoff:0,processes:{""}) { _ in fatalError() }
      try Data("changed".utf8).write(to:url(blob))
      let updated = try DeepReport.load()
      _ = try fresh.transfer([leaf],offline:true,live:updated,base:b,opened:[],cutoff:0,processes:{""}) { _ in fatalError() }
      _ = try updated.transfer([leaf],offline:true,live:updated,base:b,opened:[],cutoff:0,processes:{
        try Data("altered".utf8).write(to:url(blob), options:.atomic)
        return ""
      }) { _ in fatalError("Changed subtree must be skipped") }
      let checked = try DeepReport.load()
      var received = false
      _ = try checked.transfer([leaf],offline:true,live:try DeepReport.load(),base:b,opened:[],cutoff:0,processes:{""}) { folder in
        precondition(fm.fileExists(atPath:folder.path+"/restore.json"))
        precondition(!fm.fileExists(atPath:leaf))
        received = true
      }
      precondition(received && fm.fileExists(atPath:p))
      print("PASS packaged offline review, opt-in and simulated Trash")
    }
    print("Deep review thresholds, protection, opt-in, recheck, recovery manifest and rollback OK")
  }
}
