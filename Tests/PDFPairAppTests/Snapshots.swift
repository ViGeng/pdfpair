import AppKit
import PairCore
import PairTransport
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
    engine: liveEngine(), store: f.store, configuration: nil,
    client: { [client = f.client] _, _ in client })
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
      let heightLimit: CGFloat = content is ConnectionSheet ? 540 : 485
      #expect(rect.width <= 580 && rect.height <= heightLimit)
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
  model.target = .english
  try render("english-target-compact", Home(workspace: model).frame(width: 540, height: 475))
  model.target = .chinese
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
  #expect(!model.remoteAllowed)
  try capture("permission-required")
  let settings = Connection(model)
  #expect(model.configuration == nil && !settings.canSave && !settings.canTest)
  try render("settings-empty", ConnectionSheet(model: settings))
  settings.baseURL = "https://api.example.org/v1"
  settings.modelName = "example-model"
  settings.draft = "1"
  await settings.perform(.save)
  let configuration = try #require(model.configuration)
  #expect(!configuration.isHTTP && !settings.hasChanges)
  try render("settings", ConnectionSheet(model: Connection(model)))
  model.remoteAllowed = false
  try capture("permission-revoked")
  model.remoteAllowed = true
  model.settingsClosed()
  #expect(model.running == nil)
  #expect(await f.store.reads == 0)
  try capture("ready")
  model.layout = .sideBySide
  try capture("ready-side-by-side")
  try render(
    "test-consent",
    ConsentSheet(configuration: configuration, target: model.target, language: language) {})
  let httpService = try #require(
    APIConfiguration(
      baseURL: "http://translations.department.example.org:8080/team-a/v1",
      model: String(repeating: "long-model-", count: 15)))
  let http = Workspace(engine: StubEngine(), store: f.store, configuration: httpService) {
    [client = f.client] _, _ in client
  }
  http.language = language
  http.select([f.url])
  http.remoteAllowed = true
  try render("http-compact", Home(workspace: http).frame(width: 540, height: 475))
  let edit = Connection(http)
  try render("settings-http", ConnectionSheet(model: edit))
  try render(
    "test-consent-http",
    ConsentSheet(configuration: httpService, target: http.target, language: language) {})
  edit.baseURL = "http://other.example.org/v1"
  #expect(edit.hasChanges && edit.requiresKey && !edit.canTest && !edit.canSave)
  try render("settings-changed-server", ConnectionSheet(model: edit))
  await f.store.remove()
  model.startTranslation()
  model.select([f.url])
  try render("busy-compact", Home(workspace: model).frame(width: 540, height: 475))
  await model.running?.value
  #expect(model.needsCredential)
  try capture("missing-credential")
  settings.draft = "1"
  await settings.perform(.save)
  #expect(model.remoteAllowed)
  await settings.perform(.test)
  try render("connection-passed", ConnectionSheet(model: settings))
  model.settingsClosed()
  for (state, error) in [
    ("offline", PairError.unreachable), ("authorization", PairError.unauthorized),
    ("reply-format", PairError.replyFormat(page: 1)),
    ("reply-rows", PairError.replyRows(page: 1)),
    ("too-large", PairError.tooLarge), ("invalid-response", PairError.invalidResponse),
  ] {
    await f.client.setFault(error)
    model.startTranslation()
    await model.running?.value
    #expect(model.failure == message(for: error, in: language))
    try capture(state)
  }
  await settings.perform(.test)
  try render("connection-failed", ConnectionSheet(model: settings))
  model.target = .english
  let rejection = PairError.rejectedBlock(page: 1, block: 2, check: .meaning)
  await f.client.setFault(rejection)
  model.startTranslation()
  await model.running?.value
  #expect(model.failure == message(for: rejection, in: language))
  try render("rejected-block-compact", Home(workspace: model).frame(width: 540, height: 475))
  model.target = .chinese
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
