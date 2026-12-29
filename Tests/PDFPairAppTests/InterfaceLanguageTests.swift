import AppKit
import PairCore
import PairTransport
import Testing

@testable import PDFPairApp

@MainActor
struct InterfaceLanguageTests {
  @Test func serviceLabelsOmitThePathAndPreserveThePort() throws {
    let service = try #require(
      APIConfiguration(baseURL: "https://api.example.org:8443/team-a/v1", model: "example"))
    #expect(service.displayOrigin == "https://api.example.org:8443")
    let local = try #require(
      APIConfiguration(baseURL: "http://[::1]:8080/v1", model: "example"))
    #expect(local.displayOrigin == "http://[::1]:8080")
  }

  @Test func replyFailuresIdentifyThePageAndTheFailedCheck() {
    let failures: [(PairError, String, String)] = [
      (.replyFormat(page: 17), "wrong format", "回复格式"),
      (.replyRows(page: 17), "requested text blocks", "一一对应"),
      (.rejectedBlock(page: 17, block: 3, check: .fields), "missing or changed", "缺失或有变"),
      (.rejectedBlock(page: 17, block: 3, check: .content), "wrong language", "语言不符"),
      (.rejectedBlock(page: 17, block: 3, check: .meaning), "meaning", "原意"),
    ]
    for (failure, englishReason, chineseReason) in failures {
      let english = message(for: failure, in: .english)
      let chinese = message(for: failure, in: .chinese)
      #expect(english.contains("page 17") && english.contains(englishReason))
      #expect(chinese.contains("第 17 页") && chinese.contains(chineseReason))
      #expect(english.localizedCaseInsensitiveContains("retry") && chinese.contains("重试"))
      if case .rejectedBlock = failure {
        #expect(english.localizedCaseInsensitiveContains("text block 3"))
        #expect(chinese.contains("第 3 个待译文本块"))
      }
    }
  }

  @Test func preferencesDoNotChangeTheDocumentOrTranslationTarget() async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let suite = "PDFPairTests.\(UUID().uuidString)"
    let preferences = try #require(UserDefaults(suiteName: suite))
    defer { preferences.removePersistentDomain(forName: suite) }
    func makeWorkspace() -> Workspace {
      Workspace(engine: StubEngine(), store: fixture.store, preferences: preferences) {
        [client = fixture.client] _, _ in client
      }
    }

    let model = makeWorkspace()
    #expect(model.language == .english)
    model.select([fixture.url])
    model.target = .english
    let review = try #require(model.review())
    var changes: [InterfaceLanguage] = []
    model.onLanguageChange = { changes.append($0) }
    model.language = .chinese
    #expect(makeWorkspace().language == .chinese)
    #expect(model.target == .english)
    #expect(model.review()?.id == review.id)
    #expect(model.source == review.input)
    #expect(model.directory == review.destination.url)
    #expect(await fixture.store.reads == 0)
    #expect(await fixture.client.requests == 0)
    model.language = .english
    #expect(makeWorkspace().language == .english)
    #expect(changes == [.chinese, .english])
    preferences.set("unsupported", forKey: "interfaceLanguage")
    #expect(makeWorkspace().language == .english)
  }

  @Test func existingErrorsAndResultsFollowTheInterface() async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = fixture.workspace
    model.select([])
    #expect(model.failure == "Select one local PDF at a time.")
    model.language = .chinese
    #expect(model.failure == "请一次选择一个本地 PDF 文件。")
    let settings = Connection(model)
    settings.draft = " "
    await settings.perform(.save)
    #expect(settings.status.contains("有效密钥"))
    model.select([fixture.url])
    await fixture.store.save("1")
    model.confirmed(try #require(model.review()))
    await model.running?.value
    let saved = try #require(model.result)
    #expect(model.warnings.first?.contains("第 1 页") == true)
    model.language = .english
    #expect(model.warnings.first?.localizedCaseInsensitiveContains("page 1") == true)
    #expect(model.result == saved)
    #expect(await fixture.client.requests == 1)
  }

  @Test func nativeMenusUseTheSelectedLanguage() throws {
    _ = NSApplication.shared
    for language in InterfaceLanguage.allCases {
      let menu = AppDelegate.menu(in: language)
      let edit = try #require(menu.item(at: 1)?.submenu)
      #expect(edit.title == language.text("Edit", "编辑"))
      #expect(edit.item(at: 0)?.title == language.text("Paste", "粘贴"))
      #expect(edit.item(at: 0)?.keyEquivalent == "v")
      #expect(
        menu.item(at: 0)?.submenu?.item(at: 1)?.title == language.text("Quit PDFPair", "退出 PDFPair")
      )
    }
  }
}
