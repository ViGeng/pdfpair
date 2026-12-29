import PDFKit
import PairCore
import Testing

@testable import PairPDF

private func letter(_ name: String, title: String, indent: CGFloat) -> Data {
    let output = NSMutableData()
    var box = CGRect(x: 0, y: 0, width: 420, height: 595)
    let context = CGContext(consumer: CGDataConsumer(data: output)!, mediaBox: &box, nil)!
    context.beginPDFPage(nil)
    func draw(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        let line = NSAttributedString(string: text, attributes: [.font: NSFont(name: "Helvetica-Bold", size: size)!])
        context.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(CTLineCreateWithAttributedString(line), context)
    }
    draw(name, 32 + indent, 544, 15)
    draw(title, 32, 468, 26)
    context.endPDFPage()
    context.closePDF()
    return output as Data
}

private struct HeadingTranslator: Translator {
    let title: String

    func translate(
        _ blocks: [TextBlock], target: TargetLanguage, progress: @escaping ProgressSink
    ) async throws -> [String: String] {
        #expect(blocks.map(\.text) == [title])
        return Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, target == .english ? "Heading" : "标题") })
    }
}

@Test(arguments: [("Formlager", "Rechnung"), ("Buchwerkstatt am Park", "Ihr Termin steht fest")])
func keepsIndentedLetterheadAboveTitle(name: String, title: String) async throws {
    for language in TargetLanguage.allCases {
        let result = try await DocumentEngine().convert(
            letter(name, title: title, indent: 35), target: language,
            translator: HeadingTranslator(title: title), progress: { _ in })
        let doc = try #require(PDFDocument(data: result.pdf))
        let page = try #require(doc.page(at: 0))
        let right = page.bounds(for: .mediaBox).divided(atDistance: 420, from: .maxXEdge).slice
        let text = try #require(page.selection(for: right)?.string)
        #expect(text.contains(name))
        #expect(text.contains(language == .english ? "Heading" : "标题"))
    }
}

@Test(arguments: [("Zahlung fällig", 35.0), ("April 2027", 35.0), ("Betrag", 0.0), ("Keine Zahlung", 35.0)])
func keepsOrdinaryHeadingsTranslatable(text: String, indent: Double) throws {
    let pdf = try #require(PDFDocument(data: letter(text, title: "Rechnung", indent: indent)))
    let page = try #require(pdf.page(at: 0))
    let layout = try PageLayout(page: page, number: 1)
    #expect(layout.blocks.compactMap(\.id).count == 2)
}
