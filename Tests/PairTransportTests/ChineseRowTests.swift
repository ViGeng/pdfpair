import PairCore
import Testing

@testable import PairTransport

struct ChineseRowTests {
    @Test func compactChineseKeepsInvoiceCodesAndPageNumbersSeparate() throws {
        let block = TextBlock(id: "test", page: 1, text: "发票AB-123共12页。")
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        #expect(row.input.text == "发票[[P1V1]]共[[P1V2]]页。")
        #expect(row.input.kinds == ["literal", "number"])
        #expect(
            try row.restore("Invoice [[P1V1]] has [[P1V2]] pages.", target: .english)
                == "Invoice AB-123 has 12 pages.")
        #expect(throws: TranslationCheck.fields) {
            try row.restore("Invoice [[P1V1]] has 21 pages.", target: .english)
        }
    }

    private func check(_ source: String, valid: [String], invalid: [String]) throws {
        let block = TextBlock(id: "test", page: 1, text: source)
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        for answer in valid {
            _ = try row.restore(answer, target: .english)
        }
        for answer in invalid {
            #expect(throws: TranslationCheck.meaning) { try row.restore(answer, target: .english) }
        }
    }

    @Test func preservesTransferDirection() throws {
        try check(
            "请转账 48,50 EUR。",
            valid: ["Please transfer [[P1V1]].", "Please remit [[P1V1]] to us."],
            invalid: [
                "Do not transfer [[P1V1]].", "We will transfer [[P1V1]] to you.",
                "You will receive [[P1V1]].", "Please refund [[P1V1]].",
            ])
    }

    @Test func includesTheLastPaymentDay() throws {
        try check(
            "请最迟于 2030 年 5 月 15 日付款。",
            valid: [
                "Payment is due by [[P1V1]].", "Please pay no later than [[P1V1]].",
                "Pay on or before [[P1V1]].", "Please pay [[P1V1]] at the latest.",
            ],
            invalid: [
                "Please pay before [[P1V1]].", "Pay after [[P1V1]].", "Payment is not due by [[P1V1]].",
                "You will be paid by [[P1V1]].",
            ])
        try check(
            "账单日期为 2030-05-01。请最晚于 2030-05-15 付款。",
            valid: ["Invoice dated [[P1V1]]. Please pay by [[P1V2]]."],
            invalid: ["Invoice dated [[P1V1]]. Please pay before [[P1V2]]."])
    }

    @Test func preservesNegation() throws {
        try check(
            "账单已扣除上月结余。请勿重复扣减。",
            valid: [
                "Last month's credit was applied. Do not deduct it again.",
                "We applied the credit. Don't subtract it again.",
                "The credit has been applied and should not be deducted twice.",
            ],
            invalid: ["We applied the credit. Please deduct it again.", "The credit was applied."])
        try check(
            "虚构单据，无需实际付款。",
            valid: [
                "Fictional document. No payment is required.", "This is a sample. You do not need to pay.",
                "This is a fictional document. Actual payment is not required.",
            ],
            invalid: ["Fictional document. Payment is required.", "This is a sample. Please pay now."])
    }
}
