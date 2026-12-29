import Foundation
import PairCore
import Testing

@testable import PairTransport

struct MonthYearTests {
    @Test func chineseDatesStaySeparateFromSurroundingWords() throws {
        let statement = TextBlock(id: "title", page: 1, text: "2030 年 4 月账单")
        let title = try #require(try ProtectedRow(statement, ordinal: 1))
        #expect(title.input.text == "[[P1V1]]账单")
        #expect(title.input.kinds == ["date"])
        #expect(try title.restore("Statement for [[P1V1]]", target: .english) == "Statement for April 2030")

        let notice = TextBlock(id: "notice", page: 1, text: "请最迟于2030年5月15日付款。")
        let deadline = try #require(try ProtectedRow(notice, ordinal: 2))
        #expect(deadline.input.text == "请最迟于[[P2V1]]付款。")
        #expect(deadline.input.kinds == ["date"])
        #expect(try deadline.restore("Please pay by [[P2V1]].", target: .english) == "Please pay by 15 May 2030.")
    }

    @Test func chineseDatesPreservePrecisionAndRangeEndpoints() throws {
        let block = TextBlock(
            id: "dates", page: 1, text: "2030年01月 / 2030 年 05 月 09 日 / 2030年12月1日至31日（含首尾两日）")
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        #expect(row.input.kinds == ["date", "date", "date"])
        #expect(
            row.localTranslation(.english) == "January 2030 / 9 May 2030 / 1 December to 31 December 2030 inclusive")
        #expect(row.localTranslation(.chinese) == "2030 年 1 月 / 2030 年 5 月 9 日 / 2030 年 12 月 1 日至 31 日（含首尾两日）")
    }

    @Test func chineseDatesRejectPartialMatches() {
        for value in [
            "12030年5月", "X2030年5月", "0000年4月", "2030年00月", "2030年13月", "2030年5月00日",
            "2030 年 05 月 32 日", "2030年5月123日", "2030年5月1日至3日",
        ] {
            #expect(value.range(of: WrittenDate.pattern, options: .regularExpression) == nil)
        }
    }

    @Test func englishDatesKeepTheirPrecisionInChinese() throws {
        let block = TextBlock(
            id: "dates", page: 1, text: "15 May 2030 / May 2030 / May 15, 2030 / 8 April 2030 / 8. April 2030")
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        #expect(row.input.kinds == Array(repeating: "date", count: 5))
        #expect(
            row.localTranslation(.chinese)
                == "2030 年 5 月 15 日 / 2030 年 5 月 / 2030 年 5 月 15 日 / 2030 年 4 月 8 日 / 2030 年 4 月 8 日")
    }

    @Test func englishDatesRejectPartialMatches() {
        for value in ["115 May 2030", "X15 May 2030", "May 32, 2030", "15 may 2030", "May 20301"] {
            #expect(value.range(of: WrittenDate.pattern, options: .regularExpression) == nil)
        }
    }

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
