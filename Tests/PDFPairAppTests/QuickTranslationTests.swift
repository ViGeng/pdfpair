import Foundation
import PairCore
import Testing

@testable import PDFPairApp

@MainActor
struct QuickTranslationTests {
  private let command = "--quick-translate"

  @Test func requiresPermissionBeforeReading() async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    let model = f.workspace
    model.language = .chinese
    model.remoteAllowed = false
    let problem = await QuickTranslation.run([command, "en", f.url.path], workspace: model)
    #expect(problem == message(for: ReviewFailure.permissionRequired, in: .chinese))
    #expect(model.source == nil)
    #expect(await f.store.reads == 0)
    #expect(await f.client.requests == 0)
  }

  @Test func rejectsInvalidBatchesBeforeAnySend() async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    f.workspace.remoteAllowed = true
    await f.store.save("1")
    let link = f.folder.appendingPathComponent("Link.pdf")
    let alias = f.folder.appendingPathComponent("Alias.pdf")
    let directory = f.folder.appendingPathComponent("Folder.pdf")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: f.url)
    try FileManager.default.linkItem(at: f.url, to: alias)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    for args in [
      [], [command, "en"], [command, "de", f.url.path], ["--other", "zh", f.url.path],
    ] {
      #expect(await QuickTranslation.run(args, workspace: f.workspace) != nil)
    }
    for invalid in [
      "relative.pdf", "https://example.invalid/a.pdf", "/missing/../other.pdf",
      f.folder.appendingPathComponent("a.txt").path,
      link.path, directory.path, alias.path, f.url.path,
    ] {
      let args = [command, "zh", f.url.path, invalid]
      let problem = await QuickTranslation.run(args, workspace: f.workspace)
      #expect(problem?.contains("2") == true)
      #expect(problem?.contains(invalid) == false)
    }
    #expect(f.workspace.source == nil)
    #expect(await f.store.reads == 0)
    #expect(await f.client.requests == 0)
  }

  @Test(arguments: ExportLayout.allCases)
  func savesEachSuccessEvenWhenAnInputIsMissing(layout: ExportLayout) async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    f.workspace.remoteAllowed = true
    f.workspace.layout = layout
    await f.store.save("1")
    let original = try Data(contentsOf: f.url)
    let second = f.folder.appendingPathComponent("第二 份.PDF")
    try original.write(to: second)
    let missing = f.folder.appendingPathComponent("Missing.pdf")
    let suffix = layout == .translationOnly ? " - en - translation" : " - en"
    let occupied = f.folder.appendingPathComponent("Zahlungshinweis\(suffix).pdf")
    try Data([42]).write(to: occupied)
    let args = [command, "en", f.url.path, missing.path, second.path]
    let problem = await QuickTranslation.run(args, workspace: f.workspace)
    #expect(problem?.contains("PDF 2") == true)
    #expect(problem?.contains(missing.lastPathComponent) == false)
    let numbered = f.folder.appendingPathComponent("Zahlungshinweis\(suffix) (2).pdf")
    let last = f.folder.appendingPathComponent("第二 份\(suffix).pdf")
    #expect(try Data(contentsOf: occupied) == Data([42]))
    for url in [f.url, second, numbered, last] { #expect(try Data(contentsOf: url) == original) }
    #expect(f.workspace.result == last)
    #expect(await f.store.reads == 2)
    #expect(await f.client.requests == 2)
  }

  @Test func defaultsToTranslationOnlyAndReportsSuccess() async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    f.workspace.remoteAllowed = true
    await f.store.save("1")
    let args = [command, "zh", f.url.path]
    #expect(await QuickTranslation.run(args, workspace: f.workspace) == nil)
    #expect(f.workspace.result?.lastPathComponent == "Zahlungshinweis - zh-Hans - translation.pdf")
    #expect(await f.client.requests == 1)
  }

  @Test func reportsFailedConversionsWithoutDisclosingPaths() async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    f.workspace.language = .chinese
    f.workspace.remoteAllowed = true
    await f.store.save("1")
    await f.client.setFault(.timedOut)
    let second = f.folder.appendingPathComponent("Second.pdf")
    try FileManager.default.copyItem(at: f.url, to: second)
    let args = [command, "zh", f.url.path, second.path]
    let problem = await QuickTranslation.run(args, workspace: f.workspace)
    #expect(problem?.contains("共有 2 份") == true)
    #expect(problem?.contains("第 1 份") == true)
    #expect(problem?.contains(message(for: PairError.timedOut, in: .chinese)) == true)
    #expect(problem?.contains(f.url.lastPathComponent) == false)
    #expect(problem?.contains(f.folder.path) == false)
    #expect(await f.client.requests == 2)
    #expect(try FileManager.default.contentsOfDirectory(atPath: f.folder.path).count == 2)
  }

  @Test(arguments: [true, false])
  func pinsLaterFilesAndFoldersBeforeTheFirstRequest(replaceFolder: Bool) async throws {
    let f = try Fixture()
    defer { try? f.clean() }
    let manager = FileManager.default
    let folder = f.folder.appendingPathComponent("Selected", isDirectory: true)
    let other = f.folder.appendingPathComponent("Other", isDirectory: true)
    let previous = f.folder.appendingPathComponent("Previous", isDirectory: true)
    try manager.createDirectory(at: folder, withIntermediateDirectories: false)
    try manager.createDirectory(at: other, withIntermediateDirectories: false)
    let second = folder.appendingPathComponent("Second.pdf")
    let replacement = other.appendingPathComponent("Second.pdf")
    try manager.copyItem(at: f.url, to: second)
    // The alternate directory holds the same inode so that only the folder identity changes.
    if replaceFolder { try manager.linkItem(at: second, to: replacement) }
    let model = Workspace(engine: StubEngine(), store: f.store) { [client = f.client] _, _ in
      if replaceFolder {
        try FileManager.default.moveItem(at: folder, to: previous)
        try FileManager.default.moveItem(at: other, to: folder)
      } else {
        try Data("Changed".utf8).write(to: second, options: .atomic)
      }
      return client
    }
    model.remoteAllowed = true
    await f.store.save("1")
    let args = [command, "en", f.url.path, second.path]
    let problem = await QuickTranslation.run(args, workspace: model)
    #expect(problem?.contains("PDF 2") == true)
    let error: Error = replaceFolder ? ReviewFailure.folderChanged : AppFailure.changed
    #expect(problem?.contains(message(for: error)) == true)
    #expect(try manager.contentsOfDirectory(atPath: folder.path) == ["Second.pdf"])
    #expect(await f.store.reads == 1)
    #expect(await f.client.requests == 1)
  }
}
