// SPDX-License-Identifier: LicenseRef-PineJetty-1.2
// Copyright (c) 2026 AgentSweep contributors
// See Resources/LICENSES.txt for the original MIT grant on earlier code.
import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let m = Model()
  let workspace = Workspace()
  var toast: NSPanel?
  func notify(_ message: String) {
    toast?.orderOut(nil)
    guard let rect = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
    NSSound(named: NSSound.Name("Glass"))?.play()
    let parts = message.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true)
    let headline = parts.first.map(String.init) ?? message
    let detail = parts.count > 1 ? String(parts[1]) : ""
    let urgent = headline.contains("需要你处理") || headline.contains("授权结果未知")
      || headline.contains("Needs") || headline.contains("unconfirmed")
    let panel = NSPanel(
      contentRect: NSRect(x: rect.maxX - 392, y: rect.maxY - 116, width: 376, height: 100),
      styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    panel.level = .floating
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.contentView = NSHostingView(
      rootView: ZStack(alignment: .topTrailing) {
        Button { [weak self] in
          self?.workspace.filter = 0
          self?.workspace.page = 1
          self?.toast?.orderOut(nil)
          self?.show()
        } label: {
          VStack(alignment: .leading, spacing: 4) {
            Label(L("青松坞 PineJetty", "PineJetty"), systemImage: "bell.fill")
              .font(.caption).foregroundStyle(urgent ? .orange : sea)
            Text(headline).font(.headline).lineLimit(1)
            if !detail.isEmpty {
              Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                .truncationMode(.tail)
            }
          }
          .padding(.horizontal, 14).padding(.vertical, 10)
          .padding(.trailing, 18)
          .frame(width: 360, height: 92, alignment: .leading)
          .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
          .overlay(
            RoundedRectangle(cornerRadius: 15)
              .strokeBorder((urgent ? Color.orange : sea).opacity(0.45), lineWidth: 1)
          )
        }.buttonStyle(.plain)
        Button { [weak panel] in
          panel?.orderOut(nil)
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 14))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .padding(.top, 9)
        .padding(.trailing, 10)
      })
    panel.orderFrontRegardless()
    toast = panel
    let hold: TimeInterval = urgent ? 12 : 10
    DispatchQueue.main.asyncAfter(deadline: .now() + hold) { [weak panel] in panel?.orderOut(nil) }
  }
  var window: NSWindow!
  var item: NSStatusItem!
  func applicationDidFinishLaunching(_ notification: Notification) {
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    if let b = item.button {
      b.image = NSImage(
        systemSymbolName: "sparkles", accessibilityDescription: L("青松坞 PineJetty", "PineJetty"))
      b.imagePosition = .imageLeading
      b.toolTip = L("PineJetty · 左键查看，右键菜单", "PineJetty · Click to view, right-click for menu")
      b.target = self
      b.action = #selector(clicked)
      b.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1030, height: 725),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.title = L("青松坞 PineJetty", "PineJetty")
    window.isReleasedWhenClosed = false
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    WorkspaceView(m: m, w: workspace).install(in: window)
    window.center()
    window.setFrameAutosaveName("CacheWindow")
    m.status = { [weak self] str in self?.item.button?.title = " " + str }
    m.present = { [weak self] in self?.show() }
    let main = NSMenu()
    let submenu = NSMenu()
    let aboutItem = submenu.addItem(
      withTitle: L("关于与许可", "About & licenses"), action: #selector(about), keyEquivalent: "")
    aboutItem.target = self
    submenu.addItem(.separator())
    submenu.addItem(
      withTitle: L("关闭窗口", "Close window"), action: #selector(NSWindow.performClose(_:)),
      keyEquivalent: "w")
    submenu.addItem(
      withTitle: L("退出 PineJetty", "Quit PineJetty"),
      action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let appMenu = NSMenuItem()
    appMenu.submenu = submenu
    main.addItem(appMenu)
    NSApp.mainMenu = main
    let launch = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(
      forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
    if launch != keyAELaunchedAsLogInItem { show() }
    workspace.badge = { count in NSApp.dockTile.badgeLabel = count > 0 ? String(count) : nil }
    workspace.notify = { [weak self] in self?.notify($0) }
    workspace.onWorkspaceDirs = { [weak self] dirs in self?.m.updateWorkspaces(dirs) }
    m.pauseAutomatic = { [weak self] in self?.workspace.protect ?? true }
    workspace.start()
    m.start()
  }
  @objc func show() {
    if window.isMiniaturized { window.deminiaturize(nil) }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  @objc func clicked() {
    if NSApp.currentEvent?.type == .rightMouseUp {
      let menu = NSMenu()
      for (name, action) in [
        (L("打开 PineJetty", "Open PineJetty"), #selector(show)),
        (L("重新扫描", "Rescan"), #selector(rescan)),
        (L("关于与许可", "About & licenses"), #selector(about)),
        (L("设置与记录", "Settings & history"), #selector(options)), (L("退出", "Quit"), #selector(quit)),
      ] {
        let entry = menu.addItem(withTitle: name, action: action, keyEquivalent: "")
        entry.target = self
      }
      if let button = item.button {
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
      }
    } else {
      show()
    }
  }
  private var licenseWindow: NSWindow?
  @objc func about() {
    if licenseWindow == nil {
      let panel = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 680, height: 506),
        styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
      panel.isReleasedWhenClosed = false
      panel.title = L("关于与许可", "About & licenses")
      panel.contentView = NSHostingView(rootView: LicenseView())
      panel.contentMinSize = NSSize(width: 590, height: 400)
      panel.center()
      licenseWindow = panel
    }
    NSApp.activate(ignoringOtherApps: true)
    licenseWindow?.makeKeyAndOrderFront(nil)
  }
  @objc func quit() { NSApp.terminate(nil) }
  @objc func rescan() { m.refresh() }
  @objc func options() {
    show()
    workspace.page = 0
    if m.reviewID == nil { m.settings = true }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationWillTerminate(_ notification: Notification) {
    workspace.job?.terminate()
    m.save()
  }
}
prepareLaunch()
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
if !PineRegistration.ready {
  let accepted = MainActor.assumeIsolated { PineRegistration.choose() }
  if !accepted { exit(0) }
}
app.run()
