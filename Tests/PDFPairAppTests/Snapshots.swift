import AppKit
import PairCore
import SwiftUI
import Testing

@testable import PDFPairApp

@MainActor
@Test(arguments: InterfaceLanguage.allCases)
func nativeSnapshots(_ language: InterfaceLanguage) async throws {
  let _ = NSApplication.shared
  let f = try Fixture()
  defer { try? f.clean() }
  let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent(".build/app-snapshots", isDirectory: true)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let model = Workspace(
    engine: liveEngine(), store: f.store, client: { [client = f.client] _ in client })
  model.language = language
  func capture(_ state: String) throws {
    try render(state, Home(workspace: model).frame(width: 580, height: 485))
  }

  func render<Content: View>(_ state: String, _ content: Content) throws {
    for scheme in [ColorScheme.light, .dark] {
      let view =
        content
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, scheme)
      let host = NSHostingView(rootView: view)
      let rect = NSRect(origin: .zero, size: host.fittingSize)
      #expect(rect.width <= 580 && rect.height <= 485)
      let window = NSWindow(
        contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
      window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
      window.contentView = host
      host.frame = rect
      host.layoutSubtreeIfNeeded()
      host.displayIfNeeded()
      let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: rect))
      host.cacheDisplay(in: rect, to: bitmap)
      #expect(!window.isVisible)
      let data = try #require(bitmap.representation(using: .png, properties: [:]))
      let filename =
        language.rawValue + "-" + state + (scheme == .light ? "-light.png" : "-dark.png")
      try data.write(to: folder.appendingPathComponent(filename))
    }
  }

  try capture("initial")
  try render("initial-compact", Home(workspace: model).frame(width: 540, height: 475))
  let oversized = f.folder.appendingPathComponent("Oversized.pdf")
  try Data().write(to: oversized, options: .withoutOverwriting)
  let handle = try FileHandle(forWritingTo: oversized)
  try handle.truncate(atOffset: UInt64(Source.limit + 1))
  try handle.close()
  model.select([oversized])
  #expect(model.source == nil && model.failure == message(for: PairError.tooLarge, in: language))
  #expect(await f.store.reads == 0)
  try capture("oversized-input")
  model.select([f.url])
  try capture("ready")
  model.layout = .translationOnly
  let single = try #require(model.review())
  try render(
    "consent-translation-only",
    ConsentSheet(review: single, target: single.target, language: language) {})
  model.layout = .sideBySide
  let review = try #require(model.review())
  try render("consent", ConsentSheet(review: review, target: review.target, language: language) {})
  try render("test-consent", ConsentSheet(review: nil, target: model.target, language: language) {})
  model.confirmed(review)
  model.select([f.url])
  try render("busy-compact", Home(workspace: model).frame(width: 540, height: 475))
  await model.running?.value
  #expect(model.needsCredential)
  try capture("missing-credential")
  let settings = Connection(model)
  try render("settings", ConnectionSheet(model: settings))
  settings.draft = "1"
  await settings.perform(.save)
  await settings.perform(.test)
  try render("connection-passed", ConnectionSheet(model: settings))
  model.settingsClosed()
  for (state, error) in [
    ("offline", PairError.unreachable), ("authorization", PairError.unauthorized),
    ("too-large", PairError.tooLarge), ("invalid-response", PairError.invalidResponse),
  ] {
    await f.client.setFault(error)
    model.confirmed(try #require(model.review()))
    await model.running?.value
    #expect(model.failure != nil)
    try capture(state)
  }
  await settings.perform(.test)
  try render("connection-failed", ConnectionSheet(model: settings))
  model.choose(.example)
  try capture("offline-demo")
  model.layout = .translationOnly
  try capture("offline-translation-only")
  model.saveIn(f.folder)
  model.startExample { f.folder }
  await model.running?.value
  #expect(model.result != nil)
  try capture("completed")
  try render("completed-compact", Home(workspace: model).frame(width: 540, height: 475))
  model.reset()
  #expect(model.result == nil && model.source == nil)
}
