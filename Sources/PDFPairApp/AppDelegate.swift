import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let workspace: Workspace
  private var window: NSWindow?

  init(workspace: Workspace) { self.workspace = workspace }

  static func menu(in language: InterfaceLanguage) -> NSMenu {
    let main = NSMenu()
    let app = main.addItem(withTitle: "PDFPair", action: nil, keyEquivalent: "")
    let menu = NSMenu()
    menu.addItem(
      withTitle: language.text("Hide PDFPair", "隐藏 PDFPair"),
      action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    menu.addItem(
      withTitle: language.text("Quit PDFPair", "退出 PDFPair"),
      action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    app.submenu = menu
    let edit = main.addItem(withTitle: language.text("Edit", "编辑"), action: nil, keyEquivalent: "")
    let editing = NSMenu(title: edit.title)
    editing.addItem(
      withTitle: language.text("Paste", "粘贴"), action: #selector(NSText.paste(_:)),
      keyEquivalent: "v")
    editing.addItem(
      withTitle: language.text("Select All", "全选"), action: #selector(NSText.selectAll(_:)),
      keyEquivalent: "a")
    edit.submenu = editing
    return main
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.mainMenu = Self.menu(in: workspace.language)
    workspace.onLanguageChange = { NSApp.mainMenu = Self.menu(in: $0) }

    let view = NSHostingController(rootView: Home(workspace: workspace))
    let window = NSWindow(contentViewController: view)
    if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
      as? String,
      let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    {
      window.title = "PDFPair \(version) (\(build))"
    } else {
      window.title = "PDFPair"
    }
    window.isReleasedWhenClosed = false
    window.setContentSize(NSSize(width: 580, height: 485))
    window.center()
    self.window = window
    present()
  }

  private func present() {
    guard let window else { return }
    if window.isMiniaturized { window.deminiaturize(nil) }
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
    workspace.select(urls)
    return workspace.intakeNotice ?? workspace.failure
  }

  @objc(translatePDF:userData:error:)
  func translatePDF(
    _ pasteboard: NSPasteboard, userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString?>
  ) {
    // Filtering for file URLs can hide a second, unsupported pasteboard item.
    let urls: [URL]
    if pasteboard.pasteboardItems?.count == 1 {
      urls =
        pasteboard.readObjects(
          forClasses: [NSURL.self],
          options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    } else {
      urls = []
    }
    if let message = receive(urls) { error.pointee = message as NSString }
  }
}
