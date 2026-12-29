import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let workspace: Workspace
  private var window: NSWindow?

  init(workspace: Workspace) { self.workspace = workspace }

  func applicationDidFinishLaunching(_ notification: Notification) {
    let main = NSMenu()
    let app = main.addItem(withTitle: "PDFPair", action: nil, keyEquivalent: "")
    let menu = NSMenu()
    menu.addItem(
      withTitle: "隐藏 PDFPair", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    menu.addItem(
      withTitle: "退出 PDFPair", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    app.submenu = menu
    let edit = main.addItem(withTitle: "编辑", action: nil, keyEquivalent: "")
    let editing = NSMenu(title: "编辑")
    editing.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editing.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    edit.submenu = editing
    NSApp.mainMenu = main

    let view = NSHostingController(rootView: Home(workspace: workspace))
    let window = NSWindow(contentViewController: view)
    window.title = "PDFPair"
    window.isReleasedWhenClosed = false
    window.setContentSize(NSSize(width: 580, height: 485))
    window.center()
    self.window = window
    present()
  }

  private func present() {
    guard let window else { return }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    present()
    return true
  }

  func application(_ application: NSApplication, open urls: [URL]) { receive(urls) }

  @discardableResult
  func receive(_ urls: [URL]) -> String? {
    // The workspace exists before the window, including on cold Service launches.
    present()
    guard !workspace.busy else { return "PDFPair 正在处理文件，请稍后重试。" }
    workspace.select(urls)
    return workspace.failure
  }

  @objc(translatePDF:userData:error:)
  func translatePDF(
    _ pasteboard: NSPasteboard, userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString?>
  ) {
    let urls =
      pasteboard.readObjects(
        forClasses: [NSURL.self],
        options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    if let message = receive(urls) { error.pointee = message as NSString }
  }
}
