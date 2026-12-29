import Darwin
import Foundation
import PairCore
import PairTransport
import Testing

@testable import PDFPairApp

@MainActor
struct ConsentTests {
  @Test func permissionAndLayoutAreSharedWithFinder() async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    let suite = "PDFPairTests.\(UUID().uuidString)"
    let preferences = try #require(UserDefaults(suiteName: suite))
    defer { preferences.removePersistentDomain(forName: suite) }
    func launch(_ service: String = "https://a.example.org/v1", model: String = "test-model")
      -> Workspace
    {
      Workspace(
        engine: StubEngine(), store: f.store, preferences: preferences,
        configuration: APIConfiguration(baseURL: service, model: model)
      ) { [client = f.client] _, _ in client }
    }

    let app = launch()
    #expect(app.layout == .translationOnly)
    #expect(!app.remoteAllowed)
    app.select([f.url])
    app.startTranslation()
    #expect(app.failure == message(for: ReviewFailure.permissionRequired))
    #expect(app.running == nil)
    #expect(await f.store.reads == 0)
    let settings = Connection(app)
    settings.draft = "synthetic"
    await settings.perform(.save)
    app.settingsClosed()
    #expect(app.remoteAllowed)
    #expect(!launch("https://b.example.org/v1").remoteAllowed)
    #expect(!launch(model: "another").remoteAllowed)
    #expect(await f.client.requests == 0)
    app.startTranslation()
    await app.running?.value
    #expect(app.result?.lastPathComponent == "Zahlungshinweis - zh-Hans - translation.pdf")

    app.layout = .sideBySide
    let finder = launch()
    #expect(finder.layout == .sideBySide)
    #expect(finder.remoteAllowed)
    let args = ["--quick-translate", "en", f.url.path]
    #expect(await QuickTranslation.run(args, workspace: finder) == nil)
    #expect(finder.result?.lastPathComponent == "Zahlungshinweis - en.pdf")
    app.remoteAllowed = false
    #expect(!finder.remoteAllowed)
    #expect(await QuickTranslation.run(args, workspace: finder) != nil)
    #expect(await f.store.reads == 2)
    #expect(await f.client.requests == 2)
    app.remoteAllowed = true
    #expect(launch().remoteAllowed)
    await settings.perform(.remove)
    #expect(!launch().remoteAllowed)
    #expect(!app.remoteAllowed)
  }

  @Test func disablingRemoteTranslationDoesNotDisableOfflineExports() async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    let model = f.workspace
    model.select([f.url])
    let request = try #require(model.review())
    model.remoteAllowed = false
    model.confirmed(request)
    #expect(model.running == nil)
    model.choose(.example)
    model.startExample { f.folder }
    await model.running?.value
    #expect(model.result != nil)
    #expect(await f.store.reads == 0)
    #expect(await f.client.requests == 0)
  }

  @Test func metadataBeforeReviewDoesNotInvalidateTheDocument() async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    model.select([fixture.url])
    let previous = try #require(model.review())
    try markUsed(fixture.url)
    let review = try #require(model.review())
    #expect(review.version != previous.version)
    #expect(review.version == (try FileVersion.selected(fixture.url)))
    model.confirmed(previous)
    #expect(model.running == nil)
    #expect(await fixture.store.reads == 0)
    await fixture.store.save("1")
    model.confirmed(review)
    await model.running?.value
    #expect(model.result != nil)
    #expect(await fixture.client.requests == 1)
  }

  @Test func metadataChangeBeforeReadRequiresRetry() async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    model.select([fixture.url])
    let review = try #require(model.review())
    try markUsed(fixture.url)
    model.confirmed(review)
    await model.running?.value
    #expect(model.failure == message(for: ReviewFailure.metadataChanged))
    #expect(model.source == .file(fixture.url))
    #expect(model.directory == fixture.folder)
    #expect(await fixture.store.reads == 0)
    #expect(await fixture.client.requests == 0)
    await fixture.store.save("1")
    model.confirmed(try #require(model.review()))
    await model.running?.value
    #expect(model.result != nil)
    #expect(await fixture.client.requests == 1)
  }

  private func markUsed(_ url: URL) throws {
    let result = "test".withCString { setxattr(url.path, "org.pdfpair.test", $0, 4, 0, 0) }
    try #require(result == 0)
  }

  @Test(arguments: [true, false])
  func sameLengthRewriteIsDetected(beforeReview: Bool) async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    model.select([fixture.url])
    let version = try #require(model.version)
    let review = beforeReview ? nil : model.review()
    let handle = try FileHandle(forWritingTo: fixture.url)
    try handle.write(contentsOf: Data("!".utf8))
    try #require(futimens(handle.fileDescriptor, [version.modified, version.modified]) == 0)
    try handle.close()
    let changed = try FileVersion.selected(fixture.url)
    #expect(changed.inode == version.inode)
    #expect(changed.size == version.size)
    #expect(changed.modified.tv_sec == version.modified.tv_sec)
    #expect(changed.modified.tv_nsec == version.modified.tv_nsec)
    if let review {
      model.confirmed(review)
      await model.running?.value
    } else {
      #expect(model.review() == nil)
    }
    #expect(model.source == nil)
    #expect(model.failure != nil)
    #expect(await fixture.store.reads == 0)
    #expect(await fixture.client.requests == 0)
  }

  enum Mutation: CaseIterable {
    case replace, edit, link, reselect, language, layout, destination, replaceDirectory
  }

  @Test(arguments: Mutation.allCases)
  func revoked(_ mutation: Mutation) async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    let url = fixture.url
    let folder = fixture.folder.appendingPathComponent("output")
    let fm = FileManager.default
    try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    await fixture.store.save("1")
    model.select([url])
    model.saveIn(folder)
    let review = try #require(model.review())

    switch mutation {
    case .replace:
      try Example.document(lines: ["Neuer Brief"]).write(to: url, options: .atomic)
    case .edit:
      let handle = try FileHandle(forWritingTo: url)
      try handle.write(contentsOf: Data("%PDF-1.6".utf8))
      try handle.close()
    case .link:
      let other = fixture.folder.appendingPathComponent("other.pdf")
      try fm.moveItem(at: url, to: other)
      try fm.createSymbolicLink(at: url, withDestinationURL: other)
    case .reselect:
      model.select([url])
      model.saveIn(folder)
    case .language:
      model.target = .english
      model.target = .chinese
    case .layout:
      model.layout = .sideBySide
      model.layout = .translationOnly
    case .destination:
      model.saveIn(fixture.folder)
      model.saveIn(folder)
    case .replaceDirectory:
      try fm.moveItem(at: folder, to: fixture.folder.appendingPathComponent("old"))
      try fm.createDirectory(at: folder, withIntermediateDirectories: false)
    }
    model.confirmed(review)
    await model.running?.value
    #expect(model.failure != nil)
    #expect(model.result == nil)
    if mutation == .replaceDirectory {
      #expect(model.source == .file(url))
      #expect(model.directory == nil)
      #expect(model.failure == message(for: ReviewFailure.folderChanged))
      #expect(model.review() == nil)
    }
    #expect(await fixture.store.reads == 0)
    #expect(await fixture.client.requests == 0)
    #expect(try fm.contentsOfDirectory(atPath: folder.path).isEmpty)
  }

  @Test func layoutChangesRequireReviewAndPreserveSavedFiles() async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    model.select([fixture.url])
    let initial = try #require(model.review())
    #expect(initial.layout == .translationOnly)
    model.layout = .sideBySide
    model.confirmed(initial)
    #expect(model.running == nil)
    #expect(await fixture.store.reads == 0)
    model.target = .english
    model.layout = .translationOnly
    model.language = .chinese
    let single = try #require(model.review())
    #expect(single.layout == .translationOnly)
    #expect(single.target == .english)
    #expect(single.input == initial.input && single.destination == initial.destination)
    await fixture.store.save("1")
    model.confirmed(single)
    model.layout = .sideBySide
    #expect(model.layout == .translationOnly)
    await model.running?.value
    let saved = try #require(model.result)
    #expect(!model.warnings.isEmpty)
    model.layout = .sideBySide
    #expect(model.result == nil && model.warnings.isEmpty)
    #expect(model.source == initial.input)
    #expect(FileManager.default.fileExists(atPath: saved.path))
    #expect(await fixture.client.requests == 1)
  }

  @Test func missingCredentialAndFreshConfirmation() async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    model.select([fixture.url])
    let previous = try #require(model.review())
    model.confirmed(previous)
    await model.running?.value
    #expect(model.needsCredential)
    let connection = Connection(model)
    connection.draft = "1"
    await connection.perform(.save)
    model.settingsClosed()
    #expect(!model.needsCredential)
    #expect(await fixture.client.requests == 0)
    model.confirmed(previous)
    #expect(model.running == nil)
    #expect(await fixture.store.reads == 1)
    model.confirmed(try #require(model.review()))
    await model.running?.value
    #expect(model.result != nil)
    #expect(await fixture.client.requests == 1)
  }

  enum PickerEvent: CaseIterable { case none, open, reselect, openThenExample }

  @Test(arguments: PickerEvent.allCases, [true, false])
  func offlinePicker(event: PickerEvent, accepted: Bool) async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    await fixture.store.save("1")
    let model = fixture.workspace
    let app = AppDelegate(workspace: model)
    model.choose(.example)
    let folder = fixture.folder.appendingPathComponent("demo")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    model.startExample {
      switch event {
      case .none: break
      case .open: app.receive([fixture.url])
      case .reselect: model.choose(.example)
      case .openThenExample:
        app.receive([fixture.url])
        model.choose(.example)
      }
      return accepted ? folder : nil
    }
    await model.running?.value
    if event == .none && accepted {
      #expect(model.result != nil)
      #expect(model.directory == folder)
    } else {
      #expect(model.result == nil && model.directory != folder)
      #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
    if event == .open {
      #expect(model.source == .file(fixture.url))
      model.startExample {
        Issue.record("A document cannot launch the offline flow.")
        return folder
      }
      #expect(model.running == nil)
    }
    #expect(await fixture.store.reads == 0)
    #expect(await fixture.client.requests == 0)
  }

  @Test func cancelledBeforeRead() async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    model.select([fixture.url])
    model.confirmed(try #require(model.review()))
    model.cancel()
    await model.running?.value
    #expect(model.notice != nil)
    #expect(model.result == nil)
    #expect(await fixture.store.reads == 0)
    #expect(await fixture.client.requests == 0)
  }
}
