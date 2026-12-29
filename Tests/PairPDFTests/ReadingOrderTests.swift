import CoreGraphics
import Testing

@testable import PairPDF

private func block(_ id: String, x: CGFloat, y: CGFloat, bold: Bool = false, lines: Int = 1) -> LayoutBlock {
    let source = (0..<lines).map { row in
        SourceLine(
            text: id, bounds: CGRect(x: x, y: y - 16 * CGFloat(row), width: 140, height: 12),
            size: bold ? 14 : 12, bold: bold, color: .black)
    }
    let bounds = source.reduce(CGRect.null) { $0.union($1.bounds) }
    return LayoutBlock(id: id, lines: source, bounds: bounds)
}

@Test func independentSectionsPreserveIdentityAndGeometry() {
    let title = block("title", x: 30, y: 680, bold: true)
    let pickup = block("pickup", x: 30, y: 620, bold: true)
    let first = block("identification", x: 30, y: 584, lines: 3)
    let second = block("exception", x: 30, y: 510, lines: 2)
    let returns = block("return", x: 285, y: 620, bold: true)
    let third = block("receipt", x: 285, y: 584, lines: 2)
    let fourth = block("post", x: 285, y: 520, lines: 3)
    let footer = block("folio", x: 30, y: 32)
    let input = [title, pickup, first, returns, third, second, fourth, footer]
    let expected = [title, pickup, first, second, returns, third, fourth, footer]
    let ordered = PageLayout.readingOrder(input, pageWidth: 540)
    #expect(ordered.map(\.id) == expected.map(\.id))
    #expect(ordered.map(\.bounds) == expected.map(\.bounds))
    #expect(PageLayout.readingOrder(ordered, pageWidth: 540).map(\.id) == ordered.map(\.id))

    var ambiguous = input
    ambiguous[5] = block("crossing", x: 180, y: 510, lines: 2)
    #expect(PageLayout.readingOrder(ambiguous, pageWidth: 540).map(\.id) == ambiguous.map(\.id))
}

@Test func twoColumnInvoiceKeepsRowOrder() {
    let rows = [
        block("item", x: 30, y: 440, bold: true), block("amount", x: 290, y: 440, bold: true),
        block("fee", x: 30, y: 390, lines: 2), block("+16,00 €", x: 290, y: 390),
        block("credit", x: 30, y: 340, lines: 2), block("−8,00 €", x: 290, y: 340),
    ]
    #expect(PageLayout.readingOrder(rows, pageWidth: 500).map(\.id) == rows.map(\.id))
}
