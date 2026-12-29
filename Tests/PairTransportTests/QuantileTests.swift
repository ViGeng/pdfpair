import PairCore
import Testing

@testable import PairTransport

struct QuantileTests {
    @Test(arguments: [
        ("Wartezeit im 95. Perzentil", "等待时间的第 95 百分位数", "95th percentile wait time"),
        ("Latenz im 99. Perzentil", "延迟的第 99 百分位数", "99th percentile latency"),
        ("21. Perzentil", "第 21 百分位数", "21st percentile"),
        ("12. Perzentil", "第 12 百分位数", "12th percentile"),
    ])
    func rendersChartLabels(_ source: String, _ chinese: String, _ english: String) throws {
        let block = TextBlock(id: "chart", page: 1, text: source)
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        #expect(row.localTranslation(.chinese) == chinese)
        #expect(row.localTranslation(.english) == english)
    }

    @Test func doesNotDiscardExplanations() throws {
        let block = TextBlock(id: "text", page: 1, text: "Die Wartezeit im 95. Perzentil ist niedrig.")
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        #expect(row.localTranslation(.chinese) == nil)
        #expect(row.localTranslation(.english) == nil)
    }
}
