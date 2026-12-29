import AppKit
import PDFKit
import PairCore
import PairTransport
import SwiftUI
import Testing

@testable import PDFPairApp

let testConfiguration = APIConfiguration(baseURL: "https://example.org/v1", model: "test-model")!

extension Workspace {
  convenience init(
    engine: any PDFEngine, store: any CredentialStore, preferences: UserDefaults? = nil,
    configuration: APIConfiguration? = testConfiguration,
    client: @escaping @Sendable (String, APIConfiguration) throws -> any ModelClient
  ) {
    self.init(
      engine: engine, credentials: { _ in store }, preferences: preferences,
      configuration: configuration, client: client)
  }
}

actor MemoryStore: CredentialStore {
  var value: String?
  var reads = 0

  func read() throws -> String {
    reads += 1
    guard let value else { throw AppFailure.credentialMissing }
    return value
  }

  func save(_ value: String) { self.value = value }
  func remove() { value = nil }
}

actor StubClient: ModelClient {
  var tests = 0
  var requests = 0
  var fault: PairError?

  func setFault(_ error: PairError?) { fault = error }

  func testConnection(target: TargetLanguage) throws {
    tests += 1
    if let fault { throw fault }
  }

  func translate(_ blocks: [TextBlock], target: TargetLanguage, progress: @escaping ProgressSink)
    throws -> [String: String]
  {
    requests += 1
    if let fault { throw fault }
    return Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, "测试") })
  }
}

struct StubEngine: PDFEngine {
  func convert(
    _ source: Data, target: TargetLanguage, layout: ExportLayout, translator: any Translator,
    progress: @escaping ProgressSink
  ) async throws -> Conversion {
    progress(.extracting(completed: 1, total: 1))
    let block = TextBlock(id: "a", page: 1, text: "Zahlungshinweis")
    let texts = try await translator.translate([block], target: target, progress: progress)
    guard texts["a"] != nil else { throw PairError.incomplete }
    return Conversion(pdf: source, warnings: [.unchangedText(page: 1, count: 1)])
  }
}

@MainActor
struct Fixture {
  let store = MemoryStore()
  let client = StubClient()
  let folder: URL
  let url: URL
  let workspace: Workspace

  init() throws {
    folder = URL(fileURLWithPath: "/tmp/PDFPair-\(UUID().uuidString.prefix(12))", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    url = folder.appendingPathComponent("Zahlungshinweis.pdf")
    try Example.document().write(to: url, options: .withoutOverwriting)
    workspace = Workspace(engine: StubEngine(), store: store, client: { [client] _, _ in client })
    workspace.remoteAllowed = true
  }

  func clean() throws { try FileManager.default.removeItem(at: folder) }
}

@MainActor
@Test func coldIntakeAndConsent() async throws {
  let f = try Fixture()
  defer { try? f.clean() }
  let app = AppDelegate(workspace: f.workspace)
  #expect(app.responds(to: NSSelectorFromString("translatePDF:userData:error:")))
  #expect(app.receive([f.url]) == nil)
  #expect(f.workspace.source == .file(f.url))
  #expect(app.receive([f.url, f.url]) != nil)
  #expect(f.workspace.source == nil)
  #expect(app.receive([URL(string: "https://example.invalid/a.pdf")!]) != nil)
  #expect(app.receive([f.folder]) != nil)
  f.workspace.select([f.url])
  f.workspace.target = .english
  let stale = try #require(f.workspace.review())
  f.workspace.select([f.url])
  f.workspace.confirmed(stale)
  #expect(f.workspace.running == nil)
  #expect(await f.store.reads == 0)
  #expect(await f.client.tests == 0)
  #expect(await f.client.requests == 0)
  f.workspace.confirmed(try #require(f.workspace.review()))
  await f.workspace.running?.value
  #expect(f.workspace.failure == message(for: AppFailure.credentialMissing))
  #expect(await f.client.requests == 0)
}

@MainActor
@Test func manageCredentialsAndExplicitTest() async throws {
  let f = try Fixture()
  defer { try? f.clean() }
  let settings = Connection(f.workspace)
  settings.draft = "a\nb"
  await settings.perform(.save)
  #expect(await f.store.value == nil)
  for count in [1, 2] {
    settings.draft = String(count)
    await settings.perform(.save)
    #expect(await f.store.value == String(count))
    #expect(settings.draft.isEmpty)
  }
  #expect(await f.store.reads == 0)
  #expect(await f.client.tests == 0)
  await settings.perform(.test)
  #expect(await f.client.tests == 1)
  #expect(await f.client.requests == 0)
  await settings.perform(.remove)
  #expect(await f.store.value == nil)
}

@MainActor
@Test func failureRetryAndCancel() async throws {
  let f = try Fixture()
  defer { try? f.clean() }
  let model = f.workspace
  model.select([f.url])
  await f.store.save("1")
  await f.client.setFault(.unauthorized)
  model.confirmed(try #require(model.review()))
  await model.running?.value
  #expect(model.failure == message(for: PairError.unauthorized))
  #expect(model.result == nil)
  await f.client.setFault(nil)
  model.confirmed(try #require(model.review()))
  model.choose(.example)
  model.cancel()
  await model.running?.value
  #expect(model.result == nil)
  #expect(model.notice != nil)
  #expect(model.source == .file(f.url))
  model.confirmed(try #require(model.review()))
  await model.running?.value
  #expect(model.result != nil)
  #expect(model.failure == nil)
  #expect(model.warnings.count == 1)
  #expect(await f.client.requests == 2)
}

@MainActor
@Test func offlineExample() async throws {
  let f = try Fixture()
  defer { try? f.clean() }
  let model = f.workspace
  model.choose(.example)
  model.saveIn(f.folder)
  model.startExample { f.folder }
  await model.running?.value
  #expect(model.result != nil)
  #expect(await f.store.reads == 0)
  #expect(await f.client.requests == 0)
  let doc = try #require(PDFDocument(data: Example.document()))
  #expect(doc.pageCount == 1)
  let block = TextBlock(id: "a", page: 1, text: try #require(doc.string))
  for language in TargetLanguage.allCases {
    let map = try await Example().translate([block], target: language) { _ in }
    #expect(map["a"]?.contains(language == .chinese ? "付款通知" : "Payment notice") == true)
  }
}

@Test func exclusivePublication() async throws {
  let f = try await Fixture()
  defer { try? FileManager.default.removeItem(at: f.folder) }
  let data = try Data(contentsOf: f.url)
  let existing = f.folder.appendingPathComponent("Zahlungshinweis - zh-Hans.pdf")
  try FileManager.default.createSymbolicLink(at: existing, withDestinationURL: f.url)
  async let a = Output.publish(
    data, in: Destination(f.folder), source: .file(f.url), target: .chinese)
  async let b = Output.publish(
    data, in: Destination(f.folder), source: .file(f.url), target: .chinese)
  let outputs = try await [a, b]
  #expect(Set(outputs).count == 2)
  #expect(!outputs.contains(existing))
  #expect(try Data(contentsOf: f.url) == data)
  #expect(try existing.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true)
  #expect(try FileManager.default.contentsOfDirectory(atPath: f.folder.path).count == 4)
  await #expect(throws: PairError.renderFailed) {
    try await Output.publish(Data(), in: Destination(f.folder), source: .example, target: .english)
  }
}
