import PairCore
import Testing

@testable import PairTransport

struct MonthYearTests {
    @Test(arguments: TargetLanguage.allCases)
    func protectsIssueDateAsOneLiteral(_ target: TargetLanguage) throws {
        let block = TextBlock(id: "issue", page: 1, text: "Stadtteilzeitung / Mai 2027")
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        #expect(row.input.text == "Stadtteilzeitung / [[P1V1]]")
        #expect(row.input.kinds == ["date"])
        let title = target == .chinese ? "社区报" : "District paper"
        let date = target == .chinese ? "2027 年 5 月" : "May 2027"
        #expect(try row.restore(title + " / [[P1V1]]", target: target) == title + " / " + date)
    }

    @Test func keepsDatePrecisionWhenRenderingLocally() throws {
        let block = TextBlock(
            id: "dates", page: 1, text: "März\u{A0}2027 / 15. Mai 2030 / 1. bis einschließlich 30. Juni 2027")
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        #expect(row.input.kinds == ["date", "date", "date"])
        #expect(row.localTranslation(.chinese) == "2027 年 3 月 / 2030 年 5 月 15 日 / 2027 年 6 月 1 日至 30 日（含首尾两日）")
        #expect(row.localTranslation(.english) == "March 2027 / 15 May 2030 / 1 June to 30 June 2027 inclusive")
    }
}
