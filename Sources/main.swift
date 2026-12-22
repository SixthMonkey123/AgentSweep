import AppKit
import Carbon
import SwiftUI
import UniformTypeIdentifiers

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let m = Model()
  var window: NSWindow!
  var item: NSStatusItem!
  func applicationDidFinishLaunching(_ notification: Notification) {
    if let id = Bundle.main.bundleIdentifier,
      let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: {
        $0.processIdentifier != getpid()
      })
    {
      other.activate(options: [.activateAllWindows])
      NSApp.terminate(nil)
      return
    }
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    if let b = item.button {
      b.image = NSImage(
        systemSymbolName: "internaldrive", accessibilityDescription: L("AgentSweep", "AgentSweep"))
      b.imagePosition = .imageLeading
      b.toolTip = L("Agent 缓存助手 · 左键查看，右键菜单", "AgentSweep · Click to view, right-click for menu")
      b.target = self
      b.action = #selector(clicked)
      b.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1030, height: 725),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.title = L("AgentSweep", "AgentSweep")
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: Dashboard(m: m))
    window.center()
    window.setFrameAutosaveName("CacheWindow")
    m.status = { [weak self] str in self?.item.button?.title = " " + str }
    m.present = { [weak self] in self?.show() }
    let main = NSMenu()
    let submenu = NSMenu()
    submenu.addItem(
      withTitle: L("关闭窗口", "Close window"), action: #selector(NSWindow.performClose(_:)),
      keyEquivalent: "w")
    submenu.addItem(
      withTitle: L("退出缓存助手", "Quit AgentSweep"), action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let appMenu = NSMenuItem()
    appMenu.submenu = submenu
    main.addItem(appMenu)
    NSApp.mainMenu = main
    let launch = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(
      forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
    if launch != keyAELaunchedAsLogInItem { show() }
    m.start()
  }
  @objc func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  @objc func clicked() {
    if NSApp.currentEvent?.type == .rightMouseUp {
      let menu = NSMenu()
      for (name, action) in [
        (L("打开缓存助手", "Open AgentSweep"), #selector(show)), (L("重新扫描", "Rescan"), #selector(rescan)),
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
  @objc func quit() { NSApp.terminate(nil) }
  @objc func rescan() { m.refresh() }
  @objc func options() {
    show()
    if m.reviewID == nil { m.settings = true }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func applicationWillTerminate(_ notification: Notification) { m.save() }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
