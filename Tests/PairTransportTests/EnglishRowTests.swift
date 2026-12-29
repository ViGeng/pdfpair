import PairCore
import Testing

@testable import PairTransport

struct EnglishRowTests {
    private func check(_ source: String, valid: [String], invalid: [String]) throws {
        let block = TextBlock(id: "test", page: 1, text: source)
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        for answer in valid {
            _ = try row.restore(answer, target: .chinese)
        }
        for answer in invalid {
            #expect(throws: TranslationCheck.meaning) { try row.restore(answer, target: .chinese) }
        }
    }

    @Test func paymentDirection() throws {
        for source in ["Please transfer 48,50 EUR.", "Please pay the balance of 27,00 €."] {
            try check(
                source, valid: ["请支付[[P1V1]]。", "请向我们转账[[P1V1]]。"],
                invalid: ["无需支付[[P1V1]]。", "我们将向您转账[[P1V1]]。", "请退款[[P1V1]]。"])
        }
    }

    @Test func paymentAndDeductionNegation() throws {
        try check(
            "Fictional document. No payment is required.",
            valid: ["虚构文件，无需付款。", "此为示例，您不必支付任何费用。"],
            invalid: ["虚构文件，您需要付款。", "虚构文件。"])
        try check(
            "We have already applied the credit. Please do not deduct it again.",
            valid: ["已抵扣上月结余，请勿重复扣减。", "余额已计入，请不要再次扣除。"],
            invalid: ["已抵扣上月结余，请再次扣减。", "余额已计入。"])
    }

    @Test func inclusiveDeadlineAppliesOnlyToTheDueDate() throws {
        try check(
            "Payment is due by 15 May 2030.",
            valid: ["请最迟于[[P1V1]]付款。", "付款截止日期为[[P1V1]]。", "请于[[P1V1]]或之前支付。", "请最晚在[[P1V1]]付款。"],
            invalid: ["请于[[P1V1]]之前付款。", "最迟于[[P1V1]]前付款。", "请于[[P1V1]]之后付款。", "付款截止日期为[[P1V1]]之后。"])
        try check(
            "Written by the editor on 2030-07-14. Payment is due by 2030-08-01.",
            valid: ["编辑于[[P1V1]]撰写。请不晚于[[P1V2]]付款。"],
            invalid: ["编辑于[[P1V1]]撰写。请于[[P1V2]]前付款。"])
        try check("Report completed by 2030-04-15.", valid: ["报告于[[P1V1]]完成。"], invalid: [])
    }
}
