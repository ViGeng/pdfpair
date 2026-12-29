import PDFKit
import Testing

@testable import PairPDF

@Test func onlyWideGapsSeparateHanCells() throws {
    let data = Fixture.pdf([
        [
            ("项目", 25, 210), ("金额", 220, 210),
            ("以下是您本月的费用明细。", 25, 150),
            ("项目金额", 25, 80),
        ]
    ])
    let document = try #require(PDFDocument(data: data))
    let page = try #require(document.page(at: 0))
    let layout = try PageLayout(page: page, number: 1)
    #expect(!layout.uncertain)
    #expect(layout.blocks.map(\.text) == ["项目", "金额", "以下是您本月的费用明细。", "项目金额"])
    let item = try #require(layout.blocks.first { $0.text == "项目" })
    let amount = try #require(layout.blocks.first { $0.text == "金额" })
    #expect(item.bounds.maxX < 55)
    #expect(amount.bounds.minX > 215)
}
