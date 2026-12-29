// SPDX-License-Identifier: LicenseRef-PineJetty-1.2
import AppKit
import Security

enum PineRegistration {
  enum Verification: Equatable {
    case valid(ref: String, expires: String, scopes: [String])
    case expired(ref: String, expires: String)
    case invalid
  }

  static let key = "PineJetty.PJ-1.2"
  static let host = "https://www.tidydocklab.com/"
  static let validScopes: Set<String> = [
    "internal", "freelance", "service", "distribution", "integration", "hosting"
  ]
  static let publicKey = "MIIBCgKCAQEAqBkkRnFl/uVnORsCHOtwyNxjYcDJHd1hWkOylAi+VrE+n8IVk6VJPqe+uySQFfDDQ9pfmcHzFpkD9v7TnHzm3KFgPLU0+kDOG147g0/v/KdrWBKevboB78VL0p4WSNaDcoBoBy0tSk2GEuSl16YqQx51xjIuv2IfzgvkFESFixZiVjJsYSZvoYmOqSizTQzmL6Nuchzs1T92XPjFxCzBltUyBhzTYSvrKwjqdKtTF1NVGeLQzlgGC7FJmSVUPLicDOhp0cyzb8MidM8F248oXpvJViRZHqvIsborvNAhlnnkeaYFyMn2g6CsZKvLAFZwi4CisDsmMWSGbsGTLtcJPQIDAQAB"

  private static func isValidDate(_ text: String) -> Bool {
    guard text.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return false }
    let fmt = DateFormatter()
    fmt.calendar = Calendar(identifier: .gregorian)
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.timeZone = TimeZone(secondsFromGMT: 0)
    fmt.dateFormat = "yyyy-MM-dd"
    fmt.isLenient = false
    guard let parsed = fmt.date(from: text) else { return false }
    return fmt.string(from: parsed) == text
  }

  private static func localToday() -> String {
    let fmt = DateFormatter()
    fmt.calendar = Calendar(identifier: .gregorian)
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.timeZone = .current
    fmt.dateFormat = "yyyy-MM-dd"
    return fmt.string(from: Date())
  }

  static func verify(_ token: String, publicKeyBase64: String = publicKey, today: String? = nil) -> Verification {
    let parts = token.components(separatedBy: "|")
    guard token.utf8.count <= 1024,
      parts.count == 6,
      parts[0] == "PJ-1.2",
      parts[1].range(of: #"^PJ12-[0-9A-F]{20}$"#, options: .regularExpression) != nil,
      isValidDate(parts[2]),
      isValidDate(parts[3]),
      parts[2] <= parts[3]
    else { return .invalid }

    let scopes = parts[4].split(separator: ",", omittingEmptySubsequences: false).map(String.init)
    guard (1...validScopes.count).contains(scopes.count),
      Set(scopes).count == scopes.count,
      scopes.allSatisfy({ validScopes.contains($0) }),
      let sig = Data(base64Encoded: parts[5]),
      let bytes = Data(base64Encoded: publicKeyBase64),
      let rsa = SecKeyCreateWithData(
        bytes as CFData,
        [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic] as CFDictionary,
        nil
      )
    else { return .invalid }

    let message = Data(parts.prefix(5).joined(separator: "|").utf8)
    guard SecKeyVerifySignature(rsa, .rsaSignatureMessagePKCS1v15SHA256,
      message as CFData, sig as CFData, nil)
    else { return .invalid }

    let currentDay = today ?? localToday()
    if currentDay > parts[3] {
      return .expired(ref: parts[1], expires: parts[3])
    }
    return .valid(ref: parts[1], expires: parts[3], scopes: scopes)
  }

  static func receipt(_ token: String) -> String? {
    guard case let .valid(ref, expires, _) = verify(token) else { return nil }
    return ref + " · " + L("商业授权 · 有效期至", "Commercial · Valid through") + " " + expires
  }

  static var saved: String { UserDefaults.standard.string(forKey: key) ?? "" }
  static var ready: Bool { saved == "personal" || receipt(saved) != nil }

  @MainActor static func choose() -> Bool {
    NSApp.activate(ignoringOtherApps: true)
    enum Failure { case none, invalid, expired(String) }
    var failure = Failure.none
    while true {
      let alert = NSAlert()
      alert.messageText = L("青松坞 PineJetty · 许可与授权", "PineJetty · License")
      let status: String
      switch verify(saved) {
      case let .valid(ref, expires, _):
        status = ref + " · " + L("商业授权 · 有效期至", "Commercial · Valid through") + " " + expires
      case let .expired(_, expires):
        status = L("商业授权已于 \(expires) 到期", "License expired on \(expires)")
      case .invalid:
        status = saved == "personal" ? L("个人非商用", "Personal use") : L("未选择", "Not selected")
      }
      let extra: String
      switch failure {
      case .none:
        extra = ""
      case .invalid:
        extra = "\n" + L("授权码无效，请粘贴由 TidyDock Lab 签发的完整 1.2 商用授权码。",
                         "Invalid code. Paste a complete 1.2 commercial license code issued by TidyDock Lab.")
      case let .expired(date):
        extra = "\n" + L("授权码已于 \(date) 到期，请续费获取新的 1.2 授权码，或切换为个人非商用。",
                         "License expired on \(date). Renew for a new 1.2 code or switch to personal use.")
      }
      alert.informativeText = L("当前用途", "Current use") + " · " + status + "\n\n" +
        L("仅个人非商用免费。企业内部使用、个人接单、分发转售、嵌入集成与托管服务均须先申请并付费获取 1 年期商用授权码，离线验证。选择用途即同意使用许可。",
          "Free for personal noncommercial use only. Any enterprise, freelance, distribution, resale, embedding, or hosting use requires a paid 1-year license code verified offline. Choosing a use accepts the terms.") +
        extra
      let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 420, height: 26))
      field.placeholderString = L("粘贴 1.2 商用授权码 · 离线验证", "Paste 1.2 commercial license code")
      alert.accessoryView = field
      for title in [
        L("个人非商用", "Personal noncommercial"),
        L("验证商用授权码", "Verify license code"),
        L("申请商用/转售授权", "Request commercial license"),
        L("阅读许可", "Read terms"),
        L("取消", "Cancel")
      ] {
        alert.addButton(withTitle: title)
      }
      alert.buttons[0].keyEquivalent = ""
      switch alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue {
      case 0:
        UserDefaults.standard.set("personal", forKey: key)
        return true
      case 1:
        let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        switch verify(value) {
        case .valid:
          UserDefaults.standard.set(value, forKey: key)
          return true
        case let .expired(_, date):
          failure = .expired(date)
        case .invalid:
          failure = .invalid
        }
      case 2:
        NSWorkspace.shared.open(URL(string: host + "register/")!)
      case 3:
        let terms = NSAlert()
        terms.messageText = "PineJetty 1.2"
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 460, height: 310))
        scroll.hasVerticalScroller = true
        let text = NSTextView(frame: scroll.bounds)
        text.isEditable = false
        text.isVerticallyResizable = true
        text.textContainer?.widthTracksTextView = true
        text.string = LicenseView.Document.license.read(from: .main) ?? host + "license.txt"
        scroll.documentView = text
        terms.accessoryView = scroll
        terms.runModal()
      default:
        return false
      }
    }
  }
}
