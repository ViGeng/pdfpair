import AppKit
import Testing

@testable import PDFPairApp

@Test func strictDiagnosticArguments() {
  #expect(Entry.diagnosticTarget(["--demo-pdf", "zh"]) == .chinese)
  #expect(Entry.diagnosticTarget(["--demo-pdf", "en"]) == .english)
  #expect(Entry.diagnosticTarget(["--demo-pdf"]) == nil)
  #expect(Entry.diagnosticTarget(["--demo-pdf", "de"]) == nil)
  #expect(Entry.diagnosticTarget(["--demo-pdf", "en", "anything"]) == nil)
}

@MainActor
@Test func privateServicePasteboard() async throws {
  let f = try Fixture()
  defer { try? f.clean() }
  let delegate = AppDelegate(workspace: f.workspace)
  let board = NSPasteboard.withUniqueName()
  defer { board.releaseGlobally() }
  #expect(board.writeObjects([f.url as NSURL]))
  var problem: NSString?
  delegate.translatePDF(board, userData: nil, error: &problem)
  #expect(problem == nil)
  #expect(f.workspace.source == .file(f.url))
  #expect(f.workspace.running == nil)
  #expect(await f.client.requests == 0)
  #expect(await f.store.reads == 0)
}
