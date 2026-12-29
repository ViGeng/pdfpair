import Foundation
import PDFKit
import PairCore
import PairPDF
import Testing

@testable import PDFPairApp
@testable import PairTransport

private func noticeClient(_ target: TargetLanguage) -> TUMClient {
  TUMClient(apiKey: "synthetic") { request in
    let body = try #require(request.httpBody)
    let payload = try JSONDecoder().decode(Pipeline.Endpoint.Payload.self, from: body)
    let prompt = try #require(payload.messages.first?["content"])
    let instruction =
      target == .english
      ? "German or Chinese into English" : "German or English into Simplified Chinese"
    #expect(prompt.contains(instruction))
    let user = try #require(payload.messages.last?["content"])
    let rows = try JSONDecoder().decode([Pipeline.Endpoint.Row].self, from: Data(user.utf8))
    let chinese = [
      "FICTIONAL SAMPLE": "虚构示例", "For demonstration only": "仅供演示",
      "Payment notice": "付款通知", "Statement for [[P4V1]]": "[[P4V1]]账单",
      "Hello,": "您好：", "Here is a breakdown of your monthly charges.": "以下是您本月的费用明细。",
      "Item": "项目", "Amount": "金额", "Monthly base fee": "每月基本费用",
      "Credit from last month": "上月结余抵扣", "Amount due": "应付金额",
      "Please transfer [[P12V1]].": "请转账 [[P12V1]]。",
      "Payment is due by [[P13V1]].": "请最迟于 [[P13V1]]付款。",
      "We have already applied the credit.": "账单已扣除上月结余。",
      "Please do not deduct it again.": "请勿重复扣减。",
      "Payment recorded": "已记录付款",
      "Fictional document. No payment is required.": "虚构单据，无需实际付款。",
      "Page [[P18V1]] of [[P18V2]]": "第 [[P18V1]] 页，共 [[P18V2]] 页",
    ]
    let translations =
      target == .chinese
      ? chinese : Dictionary(uniqueKeysWithValues: chinese.map { ($0.value, $0.key) })
    let pairs = try rows.map { row in [row.id, try #require(translations[row.text])] }
    let content = String(decoding: try JSONEncoder().encode(pairs), as: UTF8.self)
    let reply = try JSONSerialization.data(withJSONObject: [
      "choices": [["message": ["role": "assistant", "content": content], "finish_reason": "stop"]]
    ])
    return HTTPReply(status: 200, body: reply)
  }
}

@Test(arguments: TargetLanguage.allCases, ExportLayout.allCases)
func translatesExportedNotices(target: TargetLanguage, layout: ExportLayout) async throws {
  let engine = DocumentEngine()
  let english = try await engine.convert(
    Example.document(), target: .english, layout: .translationOnly, translator: Example()
  ) { _ in }
  var source = english.pdf
  if target == .english {
    let chinese = try await engine.convert(
      source, target: .chinese, layout: .translationOnly, translator: noticeClient(.chinese)
    ) { _ in }
    source = chinese.pdf
  }
  let output = try await engine.convert(
    source, target: target, layout: layout, translator: noticeClient(target)
  ) { _ in }
  let document = try #require(PDFDocument(data: output.pdf))
  #expect(document.pageCount == 1)
  let page = try #require(document.page(at: 0))
  let bounds = page.bounds(for: .mediaBox)
  let translated =
    layout == .translationOnly
    ? bounds : bounds.divided(atDistance: bounds.width / 2, from: .maxXEdge).slice
  let text = try #require(page.selection(for: translated)?.string).filter { !$0.isWhitespace }
  #expect(text.contains("48,50EUR"))
  #expect(!text.contains("[["))
  if target == .chinese {
    #expect(text.contains("2030年4月账单"))
    #expect(text.contains("最迟于2030年5月15日付款"))
    #expect(text.contains("请转账48,50EUR"))
    #expect(text.contains("无需实际付款"))
    #expect(!text.contains("Payment"))
  } else {
    #expect(text.contains("StatementforApril2030"))
    #expect(text.contains("Paymentisdueby15May2030."))
    #expect(text.contains("Pleasetransfer48,50EUR."))
    #expect(text.contains("Pleasedonotdeductitagain."))
    #expect(text.contains("Nopaymentisrequired."))
    #expect(text.contains("Item") && text.contains("Amount"))
    #expect(!text.contains("付款"))
  }
  #expect(output.warnings.allSatisfy { $0 == .imagesOrAnnotations(page: 1) })
}
