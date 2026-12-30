import CryptoKit
import Darwin
import Foundation

struct MonitorPlan: Decodable, Equatable {
  struct Entry: Decodable, Equatable {
    let id: String
    let extra: [String]
  }
  let state: String
  let ref, expires: String?
  let scopes: [String]?
  let used: Int
  let limit: Int?
  let active: [Entry]
  let paused, partial: [String]
  let complete: Bool

  private struct Target: Encodable {
    let id: String
    let folder: Bool
    let extra: [String]
  }
  private struct Request: Encodable {
    let token: String
    let items: [Target]
  }
  private static let bundled = Dictionary(grouping: communityAgents(), by: \.id)
    .mapValues { Set($0.flatMap(\.extra)) }

  private typealias Schedule = @convention(c) (UnsafeRawPointer?, Int, UnsafeMutableRawPointer?, Int) -> Int32
  private static let schedule: Schedule? = {
    guard let file = Bundle.main.executableURL?.deletingLastPathComponent()
      .appendingPathComponent("libpinejetty_license.dylib"),
      let bytes = try? Data(contentsOf: file),
      SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() ==
        "02333e5c4a87ff2b32307f36b801fea312069d6f28935b36f2725fcbb8605e77",
      let handle = dlopen(file.path, RTLD_NOW | RTLD_LOCAL),
      let symbol = dlsym(handle, "pj_schedule_v1") else { return nil }
    return unsafeBitCast(symbol, to: Schedule.self)
  }()

  static func request(_ agents: [Agent], token: String = PineRegistration.saved) -> MonitorPlan? {
    guard let schedule else { return nil }
    let items = agents.map { a in
      Target(id: a.id, folder: a.app.isEmpty && UUID(uuidString: a.id) != nil,
             extra: a.extra.filter { bundled[a.id]?.contains($0) != true })
    }
    guard let input = try? JSONEncoder().encode(Request(token: token, items: items)) else { return nil }
    return input.withUnsafeBytes { buf -> MonitorPlan? in
      let n = Int(schedule(buf.baseAddress, buf.count, nil, 0))
      guard n > 0, n <= 32 * 1024 * 1024 else { return nil }
      var data = Data(count: n)
      let written = data.withUnsafeMutableBytes {
        schedule(buf.baseAddress, buf.count, $0.baseAddress, n)
      }
      guard written == n else { return nil }
      return try? JSONDecoder().decode(MonitorPlan.self, from: data)
    }
  }

  func project(_ agents: [Agent]) -> [Agent] {
    let allowed = Dictionary(uniqueKeysWithValues: active.map { ($0.id, Set($0.extra)) })
    return agents.compactMap { a in
      guard let paths = allowed[a.id] else { return nil }
      var copy = a
      copy.extra = a.extra.filter { paths.contains($0) || Self.bundled[a.id]?.contains($0) == true }
      return copy
    }
  }
}
