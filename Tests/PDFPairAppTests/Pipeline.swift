import Foundation
import PDFKit
import PairCore
import PairPDF
import Testing

@testable import PDFPairApp
@testable import PairTransport

struct Pipeline {
  enum Scenario: CaseIterable, Sendable {
    case success, truncated, malformed, missing, extra, unauthorized, timeout, lostLiteral
  }

  /// Replace only the HTTP send. The production client still builds and parses every message.
  actor Endpoint {
    let target: TargetLanguage
    let scenario: Scenario
    var calls = 0

    init(_ target: TargetLanguage, _ scenario: Scenario) {
      self.target = target
      self.scenario = scenario
    }

    struct Payload: Decodable {
      let model: String
      let messages: [[String: String]]
    }

    struct Row: Decodable {
      let id: String
      let text: String
    }

    func respond(_ request: URLRequest) throws -> HTTPReply {
      calls += 1
      #expect(request.url?.absoluteString == testConfiguration.baseURL + "/chat/completions")
      #expect(request.httpMethod == "POST")
      let data = try #require(request.httpBody)
      let payload = try JSONDecoder().decode(Payload.self, from: data)
      #expect(payload.model == testConfiguration.model)
      let user = try #require(payload.messages.last?["content"])
      let rows = try JSONDecoder().decode([Row].self, from: Data(user.utf8))
      #expect(
        rows.map(\.text) == [
          "Zahlungshinweis", "Der Betrag ist bis zum [[P2V1]] fällig.",
          "Bitte überweisen Sie [[P3V1]].", "Die Frist beträgt [[P5V1]] Tage.",
        ])
      let translations =
        target == .chinese
        ? ["付款通知", "请最迟于 [[P2V1]] 付款。", "请转账 [[P3V1]]。", "期限为 [[P5V1]] 天。"]
        : [
          "Payment notice", "Payment is due by [[P2V1]].", "Please transfer [[P3V1]].",
          "The deadline is [[P5V1]] days.",
        ]
      var pairs = zip(rows, translations).map { [$0.id, $1] }
      switch scenario {
      case .unauthorized: return HTTPReply(status: 401, body: Data())
      case .timeout: throw URLError(.timedOut)
      case .malformed: return HTTPReply(status: 200, body: Data("{".utf8))
      case .missing: pairs.removeLast()
      case .extra: pairs.append(["unexpected", "extra"])
      case .lostLiteral: pairs[2][1] = "请转账。"
      default: break
      }
      let content = String(decoding: try JSONEncoder().encode(pairs), as: UTF8.self)
      let body = try JSONSerialization.data(withJSONObject: [
        "choices": [
          [
            "message": ["role": "assistant", "content": content],
            "finish_reason": scenario == .truncated ? "length" : "stop",
          ]
        ]
      ])
      return HTTPReply(status: 200, body: body)
    }
  }

  @MainActor
  @Test(arguments: TargetLanguage.allCases)
  func probeIgnoresSelectedDocument(_ language: TargetLanguage) async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    try await confirmation("The probe made one request", expectedCount: 1) { sent in
      let model = Workspace(engine: liveEngine(), store: fixture.store) { value, config in
        TUMClient(apiKey: value, configuration: config) { request in
          sent()
          let data = try #require(request.httpBody)
          let payload = try JSONDecoder().decode(Endpoint.Payload.self, from: data)
          let user = try #require(payload.messages.last?["content"])
          let rows = try JSONDecoder().decode([Endpoint.Row].self, from: Data(user.utf8))
          #expect(rows.map(\.text) == ["Bitte überweisen Sie bis zum [[P1V1]] genau [[P1V2]]."])
          #expect(!String(decoding: data, as: UTF8.self).contains("Zahlungshinweis"))
          let answer =
            language == .chinese
            ? "请最迟于 [[P1V1]] 转账 [[P1V2]]。"
            : "Please transfer [[P1V2]] by [[P1V1]]."
          let json = String(decoding: try JSONEncoder().encode([["r1", answer]]), as: UTF8.self)
          let body = try JSONSerialization.data(withJSONObject: [
            "choices": [
              ["message": ["role": "assistant", "content": json], "finish_reason": "stop"]
            ]
          ])
          return HTTPReply(status: 200, body: body)
        }
      }
      model.select([fixture.url])
      model.target = language
      try FileManager.default.removeItem(at: fixture.url)
      let connection = Connection(model)
      connection.draft = "1"
      await connection.perform(.save)
      await connection.perform(.test)
      #expect(connection.status.contains("passed"))
      #expect(model.result == nil)
      #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.folder.path).isEmpty)
    }
  }

  @MainActor
  @Test func cancelDuringSend() async throws {
    @MainActor final class Stop {
      weak var workspace: Workspace?
      func cancel() { workspace?.cancel() }
    }
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let stop = Stop()
    let model = Workspace(engine: liveEngine(), store: fixture.store) { value, config in
      TUMClient(apiKey: value, configuration: config) { _ in
        await stop.cancel()
        return HTTPReply(status: 200, body: Data())
      }
    }
    stop.workspace = model
    model.remoteAllowed = true
    await fixture.store.save("1")
    model.select([fixture.url])
    model.confirmed(try #require(model.review()))
    await model.running?.value
    #expect(model.notice != nil && model.failure == nil && model.result == nil)
    #expect(await fixture.store.reads == 1)
    #expect(
      try FileManager.default.contentsOfDirectory(atPath: fixture.folder.path) == [
        fixture.url.lastPathComponent
      ])
  }

  private func translation(in document: PDFDocument, layout: ExportLayout) throws -> String {
    #expect(document.pageCount == 1)
    let page = try #require(document.page(at: 0))
    let sideBySide = layout == .sideBySide
    let size = CGSize(width: sideBySide ? 1190 : 595, height: 842)
    #expect(page.bounds(for: .mediaBox).size == size)
    let fullText = try #require(page.string)
    #expect(fullText.components(separatedBy: "Zahlungshinweis").count - 1 == (sideBySide ? 1 : 0))
    let frame = CGRect(x: sideBySide ? 595 : 0, y: 0, width: 595, height: 842)
    let text = try #require(page.selection(for: frame)?.string)
    #expect(!text.contains("Zahlungshinweis"))
    #expect(!text.contains("Bitte überweisen"))
    return text
  }

  @MainActor
  @Test(arguments: TargetLanguage.allCases, ExportLayout.allCases)
  func conversion(target: TargetLanguage, layout: ExportLayout) async throws {
    try await runConversion(target: target, layout: layout, scenario: .success)
  }

  @MainActor
  @Test(arguments: TargetLanguage.allCases, Scenario.allCases.filter { $0 != .success })
  func failedConversion(target: TargetLanguage, scenario: Scenario) async throws {
    try await runConversion(target: target, layout: .sideBySide, scenario: scenario)
  }

  @MainActor
  private func runConversion(target: TargetLanguage, layout: ExportLayout, scenario: Scenario)
    async throws
  {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let source = try Example.document(lines: [
      "Zahlungshinweis", "Der Betrag ist bis zum 15. Mai 2030 fällig.",
      "Bitte überweisen Sie 48,50 EUR.", "18. März 2027 um 16:00 Uhr", "Die Frist beträgt 14 Tage.",
    ])
    let url = fixture.folder.appendingPathComponent("Rechnung.pdf")
    try source.write(to: url, options: .withoutOverwriting)
    let endpoint = Endpoint(target, scenario)
    let model = Workspace(engine: liveEngine(), store: fixture.store) { value, config in
      TUMClient(apiKey: value, configuration: config) { try await endpoint.respond($0) }
    }
    let connection = Connection(model)
    connection.draft = "1"
    await connection.perform(.save)
    model.select([url])
    model.target = target
    model.layout = layout
    #expect(await endpoint.calls == 0)
    #expect(await fixture.store.reads == 0)
    let stem =
      "Rechnung - \(target.rawValue)" + (layout == .translationOnly ? " - translation" : "")
    let occupied = fixture.folder.appendingPathComponent(stem + ".pdf")
    try Data([42]).write(to: occupied, options: .withoutOverwriting)
    let review = try #require(model.review())
    #expect(review.layout == layout)
    model.confirmed(review)
    await model.running?.value
    #expect(model.source == .file(url))
    #expect(model.layout == layout)
    #expect(model.target == target)
    #expect(await endpoint.calls == 1)
    #expect(try Data(contentsOf: url) == source)
    #expect(try Data(contentsOf: occupied) == Data([42]))
    let names = try FileManager.default.contentsOfDirectory(atPath: fixture.folder.path)
    let failure: PairError? =
      switch scenario {
      case .truncated: .tooLarge
      case .unauthorized: .unauthorized
      case .timeout: .timedOut
      case .malformed: .replyFormat(page: 1)
      case .missing, .extra: .replyRows(page: 1)
      case .lostLiteral: .rejectedBlock(page: 1, block: 3, check: .fields)
      case .success: nil
      }
    if let reason = failure {
      #expect(names.count == 3)
      #expect(model.result == nil)
      #expect(model.failure == message(for: reason))
      return
    }
    #expect(names.count == 4)
    #expect(model.failure == nil)
    #expect(model.warnings.isEmpty)
    let result = try #require(model.result)
    #expect(result.lastPathComponent == stem + " (2).pdf")
    let document = try #require(PDFDocument(url: result))
    let compact = try translation(in: document, layout: layout).filter { !$0.isWhitespace }
    let expected =
      target == .chinese
      ? ["付款通知", "最迟于2030年5月15日", "转账48,50EUR", "2027年3月18日16:00", "期限为14天"]
      : [
        "Paymentnotice", "by15May2030", "transfer48,50EUR", "18March202716:00", "deadlineis14days",
      ]
    for part in expected { #expect(compact.contains(part)) }
    #expect(!compact.contains("[["))
  }

  @MainActor
  @Test(arguments: TargetLanguage.allCases, ExportLayout.allCases)
  func realExample(target: TargetLanguage, layout: ExportLayout) async throws {
    let fixture = try Fixture()
    defer { try? fixture.clean() }
    let model = Workspace(engine: liveEngine(), store: fixture.store) { _, _ in
      Issue.record("The example attempted to create a model client.")
      throw PairError.unavailable
    }
    model.layout = layout
    model.choose(.example)
    model.target = target
    model.saveIn(fixture.folder)
    model.startExample { fixture.folder }
    await model.running?.value
    #expect(model.source == .example)
    #expect(model.layout == layout)
    #expect(model.target == target)
    #expect(await fixture.store.reads == 0)
    #expect(model.warnings.isEmpty)
    let result = try #require(model.result)
    let suffix = layout == .translationOnly ? " - translation.pdf" : ".pdf"
    #expect(result.lastPathComponent.hasSuffix(" - \(target.rawValue)" + suffix))
    let document = try #require(PDFDocument(url: result))
    let text = try translation(in: document, layout: layout)
    #expect(text.contains(target == .chinese ? "最迟于" : "due by"))
    #expect(text.contains(target == .chinese ? "2030 年 4 月账单" : "Statement for April 2030"))
    #expect(text.contains(target == .chinese ? "虚构示例" : "FICTIONAL SAMPLE"))
    #expect(text.contains(target == .chinese ? "请勿重复扣减" : "do not deduct it again"))
    #expect(text.contains(target == .chinese ? "第 1 页，共 1 页" : "Page 1 of 1"))
    #expect(!text.contains("FIKTIVES MUSTER"))
    guard layout == .sideBySide else { return }
    let page = try #require(document.page(at: 0))
    let left = try #require(
      page.selection(for: CGRect(x: 0, y: 0, width: 595, height: 842))?.string)
    #expect(left.contains("Zahlungshinweis"))
    #expect(left.contains("FIKTIVES MUSTER"))
    let lines = try #require(page.selection(for: page.bounds(for: .mediaBox))?.selectionsByLine())
    for value in ["64,00 EUR", "-15,50 EUR", "48,50 EUR"] {
      let boxes = lines.filter { $0.string?.contains(value) == true }.map { $0.bounds(for: page) }
      let a = try #require(boxes.first { $0.maxX <= 595 && $0.midY > 350 })
      let b = try #require(boxes.first { $0.minX >= 595 && $0.midY > 350 })
      #expect(abs(a.midY - b.midY) < 3)
      #expect(abs(a.maxX + 595 - b.maxX) < 3)
    }
  }
}
