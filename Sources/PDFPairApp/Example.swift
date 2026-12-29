import CoreText
import Foundation
import PairCore

/// The demo letter and its fixed translations ship together. Only the German side is drawn here.
struct Example: Translator {
  private struct Row: Sendable {
    let x, y, size: CGFloat
    let bold: Bool
    let accent: Bool
    let de, zh, en: String

    init(
      _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ de: String,
      _ zh: String? = nil, _ en: String? = nil, bold: Bool = false, accent: Bool = false
    ) {
      self.x = x
      self.y = y
      self.size = size
      self.de = de
      self.zh = zh ?? de
      self.en = en ?? de
      self.bold = bold
      self.accent = accent
    }
  }

  private static let rows = [
    Row(85, 777, 12, "FIKTIVES MUSTER", "虚构示例", "FICTIONAL SAMPLE", bold: true, accent: true),
    Row(420, 777, 11, "Nur zur Demonstration", "仅供演示", "For demonstration only"),
    Row(56, 687, 32, "Zahlungshinweis", "付款通知", "Payment notice", bold: true),
    Row(
      57, 655, 14, "Abrechnung für April 2030", "2030 年 4 月账单", "Statement for April 2030",
      accent: true),
    Row(56, 595, 14, "Guten Tag,", "您好：", "Hello,"),
    Row(
      56, 565, 14, "hier finden Sie die Übersicht Ihrer monatlichen Kosten.", "以下是您本月的费用明细。",
      "Here is a breakdown of your monthly charges."),
    Row(72, 507, 12, "Position", "项目", "Item", bold: true, accent: true),
    Row(467, 507, 12, "Betrag", "金额", "Amount", bold: true, accent: true),
    Row(72, 465, 14, "Monatlicher Grundpreis", "每月基本费用", "Monthly base fee"),
    Row(446, 465, 14, "64,00 EUR"),
    Row(72, 423, 14, "Guthaben aus dem Vormonat", "上月结余抵扣", "Credit from last month"),
    Row(441.34, 423, 14, "-15,50 EUR"),
    Row(72, 376, 15, "Zu zahlender Betrag", "应付金额", "Amount due", bold: true),
    Row(441, 376, 15, "48,50 EUR", bold: true),
    Row(
      56, 305, 16, "Bitte überweisen Sie 48,50 EUR.", "请转账 48,50 EUR。",
      "Please transfer 48,50 EUR.", bold: true),
    Row(
      56, 276, 14, "Der Betrag ist bis zum 15. Mai 2030 fällig.", "请最迟于 2030 年 5 月 15 日付款。",
      "Payment is due by 15 May 2030."),
    Row(
      74, 213, 13, "Das Guthaben ist bereits berücksichtigt.", "账单已扣除上月结余。",
      "We have already applied the credit.", bold: true),
    Row(
      74, 188, 13, "Bitte ziehen Sie es nicht erneut ab.", "请勿重复扣减。",
      "Please do not deduct it again."),
    Row(80, 128, 12, "Zahlung vermerkt", "已记录付款", "Payment recorded"),
    Row(
      56, 54, 11, "Fiktiver Beleg ohne Zahlungsverpflichtung", "虚构单据，无需实际付款",
      "Fictional document. No payment is required.", accent: true),
    Row(459, 54, 11, "Seite 1 von 1", "第 1 页，共 1 页", "Page 1 of 1"),
  ]

  static func document(lines: [String]? = nil) throws -> Data {
    var paper = CGRect(x: 0, y: 0, width: 595, height: 842)
    let data = NSMutableData()
    guard let consumer = CGDataConsumer(data: data),
      let context = CGContext(consumer: consumer, mediaBox: &paper, nil)
    else { throw AppFailure.example }
    context.beginPDFPage(nil)
    let ink = CGColor(red: 0.09, green: 0.18, blue: 0.26, alpha: 1)
    let accent = CGColor(red: 0.02, green: 0.38, blue: 0.44, alpha: 1)
    let rule = CGColor(red: 0.75, green: 0.83, blue: 0.85, alpha: 1)
    let tint = CGColor(red: 0.90, green: 0.96, blue: 0.96, alpha: 1)
    let content: [Row]
    if let lines {
      content = lines.enumerated().map {
        Row(60, CGFloat(750 - $0.offset * 75), $0.offset == 0 ? 23 : 15, $0.element)
      }
    } else {
      content = rows
      func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: CGColor) {
        context.setFillColor(color)
        context.fill(CGRect(x: x, y: y, width: width, height: height))
      }
      bar(56, 778, 12, 14, accent)
      bar(63, 772, 12, 14, CGColor(red: 0.17, green: 0.68, blue: 0.67, alpha: 1))
      bar(56, 746, 483, 2, accent)
      bar(56, 492, 483, 40, tint)
      bar(56, 449, 483, 0.75, rule)
      bar(56, 358, 483, 48, tint)
      bar(56, 406, 483, 1, accent)
      bar(56, 184, 3, 42, accent)
      context.setStrokeColor(accent)
      context.stroke(CGRect(x: 56, y: 127, width: 12, height: 12))
      bar(56, 81, 483, 0.75, rule)
    }
    for row in content {
      let font = CTFontCreateWithName(
        (row.bold ? "Helvetica-Bold" : "Helvetica") as CFString, row.size, nil)
      let line = NSAttributedString(
        string: row.de,
        attributes: [
          NSAttributedString.Key(kCTFontAttributeName as String): font,
          NSAttributedString.Key(kCTForegroundColorAttributeName as String): row.accent
            ? accent : ink,
        ])
      context.textPosition = CGPoint(x: row.x, y: row.y)
      CTLineDraw(CTLineCreateWithAttributedString(line), context)
    }
    context.endPDFPage()
    context.closePDF()
    return data as Data
  }

  func translate(
    _ blocks: [TextBlock], target: TargetLanguage,
    progress: @escaping ProgressSink
  ) async throws -> [String: String] {
    var result = [String: String]()
    for (index, block) in blocks.enumerated() {
      try Task.checkCancellation()
      var rest = block.text.filter { !$0.isWhitespace }
      var parts = [String]()
      while !rest.isEmpty {
        guard
          let passage = Self.rows.first(where: {
            rest.hasPrefix($0.de.filter { !$0.isWhitespace })
          })
        else { throw AppFailure.example }
        rest.removeFirst(passage.de.filter { !$0.isWhitespace }.count)
        parts.append(target == .chinese ? passage.zh : passage.en)
      }
      guard !parts.isEmpty else { throw AppFailure.example }
      result[block.id] = parts.joined(separator: "\n")
      progress(.translating(completed: index + 1, total: blocks.count))
    }
    return result
  }
}
