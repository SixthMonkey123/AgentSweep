// SPDX-License-Identifier: LicenseRef-PineJetty-1.2
// Copyright (c) 2026 AgentSweep contributors
import SwiftUI

struct LicenseView: View {
  enum Document: String, CaseIterable {
    case license = "LICENSE"
    case credits = "NOTICE.md"
    case upstream = "LICENSES.txt"
    case runtime = "LicenseNotices.txt"
    case dependencies = "RustNotices.txt"

    var title: String {
      switch self {
      case .license: return L("使用许可", "Terms")
      case .credits: return L("致谢", "Credits")
      case .upstream: return L("历史与上游许可", "Earlier & upstream licenses")
      case .runtime: return L("授权组件", "Runtime")
      case .dependencies: return L("引擎依赖", "Engine dependencies")
      }
    }

    func read(from bundle: Bundle) -> String? {
      guard let file = bundle.url(forResource: rawValue, withExtension: nil) else { return nil }
      return try? String(contentsOf: file, encoding: .utf8)
    }
  }

  @State private var selection = Document.license
  private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("PineJetty " + (version ?? "")).font(.title.bold())
        Spacer()
        let root = "https://github.com/SixthMonkey123/PineJetty"
        if let url = URL(string: root + (version.map { "/tree/v" + $0 } ?? "")) {
          Link(L("查看公开源码", "Client source"), destination: url)
        }
      }
      Text("Copyright (c) 2026 AgentSweep contributors").font(.callout)
      Text(L("仅个人非商用免费；任何商用、企业内部使用或转售均须先申请并付费授权。",
             "Free for personal noncommercial use only. Commercial, enterprise, or resale use requires a paid license."))
        .fixedSize(horizontal: false, vertical: true).foregroundStyle(.secondary)
      HStack {
        Button(L("许可与授权", "License")) { _ = PineRegistration.choose() }
        Link("TidyDock Lab", destination: URL(string: "https://www.tidydocklab.com/")!)
      }
      Picker(L("许可文件", "License file"), selection: $selection) {
        ForEach(Document.allCases, id: \.self) { doc in Text(doc.title).tag(doc) }
      }.pickerStyle(.segmented).labelsHidden()
      ScrollView {
        Text(verbatim: selection.read(from: .main) ?? L("无法读取随附文件，请重新解压完整安装包。",
                                                         "File unavailable. Extract the complete release archive."))
          .font(.system(.callout, design: .monospaced)).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(12)
      }.id(selection).background(.background, in: RoundedRectangle(cornerRadius: 8))
    }.padding(22)
  }
}
