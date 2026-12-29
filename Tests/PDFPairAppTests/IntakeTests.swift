import AppKit
import PairCore
import Testing

@testable import PDFPairApp

@Test func strictDiagnosticArguments() throws {
  for (code, language) in [("zh", TargetLanguage.chinese), ("en", .english)] {
    let args = ["--demo-pdf", code]
    let pair = try #require(Entry.diagnosticOptions(args))
    #expect(pair.target == language && pair.layout == .sideBySide)
    let single = try #require(Entry.diagnosticOptions(args + ["--translation-only"]))
    #expect(single.target == language && single.layout == .translationOnly)
  }
  for invalid in [
    ["--demo-pdf"], ["--demo-pdf", "de"], ["--demo-pdf", "en", "anything"],
    ["--demo-pdf", "--translation-only"], ["--demo-pdf", "en", "--translation-only", "file.pdf"],
  ] {
    #expect(Entry.diagnosticOptions(invalid) == nil)
  }
}

@MainActor
struct IntakeTests {
  enum Route: CaseIterable {
    case openDocuments, service

    @MainActor
    func deliver(_ urls: [URL], to delegate: AppDelegate) throws -> String? {
      switch self {
      case .openDocuments:
        // Quick Actions and Open With both deliver URLs before or after the window exists.
        delegate.application(.shared, open: urls)
        return nil
      case .service:
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        try #require(board.writeObjects(urls.map { $0 as NSURL }))
        var problem: NSString?
        delegate.translatePDF(board, userData: nil, error: &problem)
        return problem as String?
      }
    }
  }

  @Test(arguments: Route.allCases)
  func firstAndSubsequentSelectionsPreserveOriginals(_ route: Route) async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    let model = f.workspace
    let delegate = AppDelegate(workspace: model)
    let folder = f.folder.appendingPathComponent("PDF 示例", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    let first = folder.appendingPathComponent("Rechnung 账单 1.PDF")
    let next = f.folder.appendingPathComponent("Rechnung 账单 2.pdf")
    try FileManager.default.copyItem(at: f.url, to: first)
    try FileManager.default.copyItem(at: f.url, to: next)
    for url in [first, next] {
      let problem = try route.deliver([url], to: delegate)
      #expect(problem == nil)
      #expect(model.failure == nil)
      #expect(model.running == nil)
      let review = try #require(model.review())
      #expect(review.input == .file(url))
      #expect(review.version == (try FileVersion.selected(url)))
      #expect(review.destination.url == url.deletingLastPathComponent())
    }
    #expect(await f.store.reads == 0)
    #expect(await f.client.tests == 0)
    #expect(await f.client.requests == 0)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
    #expect(try FileManager.default.contentsOfDirectory(atPath: f.folder.path).count == 3)
  }

  @Test(arguments: Route.allCases)
  func rejectedSelectionsNeverFallBackToOneFile(_ route: Route) async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    let model = f.workspace
    let delegate = AppDelegate(workspace: model)
    let other = f.folder.appendingPathComponent("Other.pdf")
    try FileManager.default.copyItem(at: f.url, to: other)
    let text = f.folder.appendingPathComponent("Notes.txt")
    try Data("Notes".utf8).write(to: text)
    let remote = try #require(URL(string: "https://example.invalid/a.pdf"))
    for urls in [[text], [remote], [f.url, other], [f.url, text], [f.url, remote]] {
      model.select([f.url])
      let problem = try route.deliver(urls, to: delegate)
      #expect(model.failure?.isEmpty == false)
      if route == .service { #expect(problem == model.failure) }
      #expect(model.source == nil)
      #expect(model.review() == nil)
      #expect(model.running == nil)
    }
    #expect(await f.store.reads == 0)
    #expect(await f.client.requests == 0)
  }

  @Test(arguments: Route.allCases)
  func busyHandoffReportsRejectionAndPreservesTheJob(_ route: Route) async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    let model = f.workspace
    let delegate = AppDelegate(workspace: model)
    let incoming = f.folder.appendingPathComponent("Other.pdf")
    try FileManager.default.copyItem(at: f.url, to: incoming)
    await f.store.save("1")
    model.select([f.url])
    let review = try #require(model.review())
    model.confirmed(review)
    // Both calls run on the main actor before the conversion task gets its first turn.
    let running = try #require(model.running)
    let problem = try route.deliver([incoming], to: delegate)
    #expect(model.intakeNotice?.isEmpty == false)
    if route == .service { #expect(problem == model.intakeNotice) }
    #expect(model.running == running)
    #expect(model.source == review.input)
    #expect(model.version == review.version)
    #expect(model.directory == review.destination.url)
    await running.value
    #expect(model.intakeNotice == nil)
    #expect(model.failure == nil)
    #expect(model.result != nil)
    #expect(await f.store.reads == 1)
    #expect(await f.client.requests == 1)
  }
}
