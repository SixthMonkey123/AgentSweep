import Foundation

// Paired with Tests/codex_loopback.py. No real login or provider in this harness.
@main struct CodexTests {
  static func main() throws {
    let args = CommandLine.arguments
    let client = CodexReviewer(
      executable: URL(fileURLWithPath: args[1]), home: URL(fileURLWithPath: args[2]),
      policy: URL(fileURLWithPath: args[3]))
    let prompt =
      "#1 bytes=8192 copy=true agentWrite=false\n#2 bytes=4096 copy=false agentWrite=false\n合成样本"
    do {
      let result = try client.run(prompt, timeout: args[4] == "timeout" ? 0.08 : 14)
      precondition(args[4] == "success" && result.contains("fixture-ok"))
    } catch CodexReviewer.Failure.timeout { precondition(args[4] == "timeout") } catch CodexReviewer
      .Failure.unavailable
    { precondition(args[4] == "unavailable") } catch CodexReviewer.Failure.failed {
      precondition(args[4] == "failed")
    }
    do {
      _ = try client.run(String(repeating: "x", count: CodexReviewer.limit + 1))
      fatalError("oversized input accepted")
    } catch CodexReviewer.Failure.tooLarge {}
    print("PASS " + args[4])
  }
}
