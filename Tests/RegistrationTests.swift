import Foundation

// Minimal shims matching PineJetty's localization and license reader helpers.
func L(_ zh: String, _ en: String) -> String { zh }
enum LicenseView {
  enum Document {
    case license
    func read(from bundle: Bundle) -> String? { nil }
  }
}

func run(_ exe: String, _ args: [String], stdin: Data? = nil) -> Data {
  let proc = Process()
  proc.executableURL = URL(fileURLWithPath: exe)
  proc.arguments = args
  let outPipe = Pipe()
  let errPipe = Pipe()
  proc.standardOutput = outPipe
  proc.standardError = errPipe
  if let stdin {
    let inPipe = Pipe()
    proc.standardInput = inPipe
    try! proc.run()
    inPipe.fileHandleForWriting.write(stdin)
    try! inPipe.fileHandleForWriting.close()
  } else {
    try! proc.run()
  }
  let out = outPipe.fileHandleForReading.readDataToEndOfFile()
  let err = errPipe.fileHandleForReading.readDataToEndOfFile()
  proc.waitUntilExit()
  if proc.terminationStatus != 0 {
    fatalError("Command failed (\(exe) \(args)): \(String(data: err, encoding: .utf8) ?? "")")
  }
  return out
}

func sign(_ body: String, keyPath: String) -> String {
  let sig = run("/usr/bin/openssl", ["dgst", "-sha256", "-sign", keyPath], stdin: Data(body.utf8))
  return body + "|" + sig.base64EncodedString()
}

func assertEq<T: Equatable>(_ actual: T, _ expected: T, _ label: String) {
  if actual != expected {
    fatalError("FAIL [\(label)]: expected \(expected), got \(actual)")
  }
}

@main
struct RegistrationTests {
  static func main() {
    let args = CommandLine.arguments
    if args.count == 5 && args[1] == "--verify" {
      let res = PineRegistration.verify(args[3], publicKeyBase64: args[2], today: args[4])
      guard case .valid = res else {
        fatalError("FAIL [cross-check]: got \(res)")
      }
      print("PASS · cross-check verified \(res)")
      return
    }

    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pj12-test-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }

    let keyPath = dir.appendingPathComponent("test.pem").path
    _ = run("/usr/bin/openssl", ["genrsa", "-out", keyPath, "2048"])
    let pubDer = run("/usr/bin/openssl", ["rsa", "-in", keyPath, "-RSAPublicKey_out", "-outform", "DER"])
    let pubB64 = pubDer.base64EncodedString()

    let ref = "PJ12-0123456789ABCDEF0123"
    let validToken = sign("PJ-1.2|\(ref)|2026-12-29|2027-12-29|distribution,internal", keyPath: keyPath)

    // 1. Valid on issue date and on expiry date (inclusive).
    assertEq(
      PineRegistration.verify(validToken, publicKeyBase64: pubB64, today: "2026-12-29"),
      .valid(ref: ref, expires: "2027-12-29", scopes: ["distribution", "internal"]),
      "valid on issued date"
    )
    assertEq(
      PineRegistration.verify(validToken, publicKeyBase64: pubB64, today: "2027-12-29"),
      .valid(ref: ref, expires: "2027-12-29", scopes: ["distribution", "internal"]),
      "valid on expiry date"
    )

    // 2. Expired the day after expiry.
    assertEq(
      PineRegistration.verify(validToken, publicKeyBase64: pubB64, today: "2027-12-30"),
      .expired(ref: ref, expires: "2027-12-29"),
      "expired after expiry date"
    )

    // 3. Tampered expiry date rejected.
    let tamperedExpiry = validToken.replacingOccurrences(of: "2027-12-29", with: "2099-12-31")
    assertEq(
      PineRegistration.verify(tamperedExpiry, publicKeyBase64: pubB64, today: "2026-12-29"),
      .invalid,
      "tampered expiry"
    )

    // 4. Tampered scope rejected.
    let tamperedScope = validToken.replacingOccurrences(of: "distribution,internal", with: "hosting")
    assertEq(
      PineRegistration.verify(tamperedScope, publicKeyBase64: pubB64, today: "2026-12-29"),
      .invalid,
      "tampered scope"
    )

    // 5. Invalid calendar date rejected even if validly signed.
    let badDate = sign("PJ-1.2|\(ref)|2026-12-29|2027-02-30|internal", keyPath: keyPath)
    assertEq(
      PineRegistration.verify(badDate, publicKeyBase64: pubB64, today: "2026-12-29"),
      .invalid,
      "invalid calendar date"
    )

    // 6. Legacy 5-part PJ-1.1-r2 token rejected.
    let legacyToken = sign("PJ-1.1-r2|PJ11-0123456789ABCDEF0123|2026-12-29T00:00:00+00:00|internal", keyPath: keyPath)
    assertEq(
      PineRegistration.verify(legacyToken, publicKeyBase64: pubB64, today: "2026-12-29"),
      .invalid,
      "legacy PJ-1.1-r2 rejected"
    )

    // 7. Duplicate or unknown scopes rejected.
    let dupScope = sign("PJ-1.2|\(ref)|2026-12-29|2027-12-29|internal,internal", keyPath: keyPath)
    assertEq(
      PineRegistration.verify(dupScope, publicKeyBase64: pubB64, today: "2026-12-29"),
      .invalid,
      "duplicate scope rejected"
    )
    let unknownScope = sign("PJ-1.2|\(ref)|2026-12-29|2027-12-29|unknown", keyPath: keyPath)
    assertEq(
      PineRegistration.verify(unknownScope, publicKeyBase64: pubB64, today: "2026-12-29"),
      .invalid,
      "unknown scope rejected"
    )

    print("PASS · RegistrationTests (PJ-1.2 signature, expiry, tamper, date, legacy rejection)")
  }
}
