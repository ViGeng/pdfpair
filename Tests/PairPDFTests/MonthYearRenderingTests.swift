import PDFKit
import PairCore
import PairPDF
import Testing

private struct IssueTranslator: Translator {
    func translate(
        _ blocks: [TextBlock], target: TargetLanguage, progress: @escaping ProgressSink
    ) async throws -> [String: String] {
        let headings =
            target == .chinese
            ? ["社区报 / 2027年5月", "社区报 / 2027月"]
            : ["District paper / May 2027", "District paper / July 2027"]
        return Dictionary(uniqueKeysWithValues: zip(blocks.map(\.id), headings))
    }
}

@Test(arguments: TargetLanguage.allCases)
func monthYearRenderingRejectsMissingOrChangedMonths(_ target: TargetLanguage) async throws {
    let source = Fixture.pdf([
        [("Stadtteilzeitung / Mai 2027", 25, 210), ("Stadtteilzeitung / Juni 2027", 25, 155)]
    ])
    let result = try await DocumentEngine().convert(source, target: target, translator: IssueTranslator()) { _ in }
    #expect(result.warnings.count == 1)
    #expect(result.warnings.first?.contains("1 处译文的日期") == true)
    let document = try #require(PDFDocument(data: result.pdf))
    let page = try #require(document.page(at: 0))
    let bounds = page.bounds(for: .mediaBox)
    let right = bounds.divided(atDistance: bounds.width / 2, from: .maxXEdge).slice
    let text = try #require(page.selection(for: right)?.string).filter { !$0.isWhitespace }
    #expect(text.contains(target == .chinese ? "社区报/2027年5月" : "Districtpaper/May2027"))
    #expect(text.contains("Stadtteilzeitung/Juni2027"))
}
