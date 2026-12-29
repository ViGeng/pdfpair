import Foundation
import PairCore
import Testing

@testable import PairTransport

struct RowSafetyTests {
    private func protect(_ text: String) throws -> ProtectedRow {
        try #require(try ProtectedRow(TextBlock(id: "unit", page: 1, text: text), ordinal: 1))
    }

    private func check(_ text: String, english: String, chinese: String, wrongEN: [String], wrongZH: [String])
        throws
    {
        let row = try protect(text)
        for (target, correct, incorrect) in [
            (TargetLanguage.english, english, wrongEN), (.chinese, chinese, wrongZH),
        ] {
            _ = try row.restore(correct, target: target)
            for output in incorrect {
                #expect(throws: PairError.invalidResponse) { try row.restore(output, target: target) }
            }
        }
    }

    @Test(arguments: TargetLanguage.allCases)
    func preservesInvoiceLabelsAndFormalNamesLocally(_ target: TargetLanguage) async throws {
        let fixed = [
            "IBAN", "BIC:", "BIC: ABCDDEFFXXX", " EUR ", "Dr. Max Müller", "Prof. Dr. Julia von Stein",
        ]
        let blocks = fixed.map { TextBlock(id: $0, page: 1, text: $0) }
        let client = TUMClient(apiKey: "") { _ in
            Issue.record("An invariant label left the client.")
            throw PairError.unreachable
        }
        let actual = try await client.translate(blocks, target: target) { _ in }
        #expect(actual == Dictionary(uniqueKeysWithValues: zip(fixed, fixed)))
    }

    @Test(arguments: TargetLanguage.allCases)
    func preservesExactShortNamesInTranslatedRows(_ target: TargetLanguage) async throws {
        let client = TUMClient(apiKey: "synthetic") { request in
            let rows = try Payload(request).rows()
            let pairs = rows.map { [$0.id, $0.id == "r1" ? (target == .chinese ? "账单" : "Invoice") : $0.text] }
            return try success(String(decoding: JSONEncoder().encode(pairs), as: UTF8.self))
        }
        let source = ["Rechnung", "Müller", "Anna Maria Schmidt", "BIC: ABCDDEFF", "Buchwerkstatt am Park"]
        let blocks = source.map { TextBlock(id: $0, page: 1, text: $0) }
        let translated = try await client.translate(blocks, target: target) { _ in }
        #expect(translated["Rechnung"] != "Rechnung")
        for value in source.dropFirst() { #expect(translated[value] == value) }
    }

    @Test func paymentRolesFollowTheirAmounts() throws {
        try check(
            "Frau Anna Meyer erhält 15,00 €. Bitte zahlen Sie 95,00 €.",
            english: "Ms [[P1V1]] receives [[P1V2]]. Please pay [[P1V3]].",
            chinese: "[[P1V1]]女士收到[[P1V2]]。请支付[[P1V3]]。",
            wrongEN: [
                "Ms [[P1V1]] pays [[P1V2]]. Please pay [[P1V3]].",
                "Ms [[P1V1]] receives [[P1V2]]. We will pay you [[P1V3]].",
            ],
            wrongZH: [
                "[[P1V1]]女士支付[[P1V2]]。请支付[[P1V3]]。",
                "[[P1V1]]女士收到[[P1V2]]。我们将向您支付[[P1V3]]。",
            ])
    }

    @Test func localRulesDoNotSwallowProse() throws {
        for source in ["IBAN prüfen", "Dr. Max Müller zahlt morgen.", "Bitte sofort zahlen.", "RECHNUNG"] {
            let row = try protect(source)
            #expect(row.localTranslation(.chinese) == nil)
            #expect(throws: PairError.invalidResponse) { try row.restore(row.input.text, target: .chinese) }
        }
        try check(
            "Betrag in EUR", english: "Amount in [[P1V1]]", chinese: "金额（[[P1V1]]）",
            wrongEN: ["Amount in USD"], wrongZH: ["金额（美元）"])
    }

    @Test(arguments: TargetLanguage.allCases)
    func invoiceWithLocalLabelsKeepsWireIDs(_ target: TargetLanguage) async throws {
        let rows = ["IBAN", "Rechnung", "EUR", "Dr. Max Müller", "Guthaben: 25,00 €"]
        let blocks = rows.enumerated().map { TextBlock(id: String($0.offset), page: 1, text: $0.element) }
        let title = target == .chinese ? "账单" : "Invoice"
        let credit = target == .chinese ? "账户余额：" : "Credit: "
        let client = TUMClient(apiKey: "synthetic") { request in
            let wire = try Payload(request).rows()
            #expect(wire.map(\.id) == ["r2", "r5"])
            let reply = [["r2", title], ["r5", credit + "[[P5V1]]"]]
            return try success(String(decoding: JSONEncoder().encode(reply), as: UTF8.self))
        }
        let result = try await client.translate(blocks, target: target) { _ in }
        #expect(
            blocks.compactMap { result[$0.id] } == ["IBAN", title, "EUR", "Dr. Max Müller", credit + "25,00 €"])
    }

    @Test func allowsOnlyDateRangeSeparators() throws {
        try check(
            "Gültig vom 01.01.2026 bis 31.12.2026",
            english: "Valid [[P1V1]] – [[P1V2]]", chinese: "有效期：[[P1V1]]-[[P1V2]]",
            wrongEN: ["Valid [[P1V1]] + [[P1V2]]"], wrongZH: ["有效期：-[[P1V1]]至[[P1V2]]"])
        try check(
            "Beträge: 1,50 € und 2,35 €",
            english: "Amounts: [[P1V1]] and [[P1V2]]", chinese: "金额：[[P1V1]]和[[P1V2]]",
            wrongEN: ["Amounts: [[P1V1]] – [[P1V2]]"], wrongZH: ["金额：[[P1V1]]-[[P1V2]]"])
    }

    @Test func rejectsNewPaymentNegation() throws {
        try check(
            "Bitte zahlen Sie 95,00 €.",
            english: "Please pay [[P1V1]].", chinese: "请支付[[P1V1]]。",
            wrongEN: [
                "Please do not pay [[P1V1]].", "No payment of [[P1V1]] is required.",
                "You don't need to pay [[P1V1]].", "We will pay you [[P1V1]].",
            ],
            wrongZH: ["请勿支付[[P1V1]]。", "无需付款[[P1V1]]。", "请不要转账[[P1V1]]。", "我们将向您支付[[P1V1]]。"])
        try check(
            "Überweisen Sie 37,50 € bis zum 18.09.2028.",
            english: "Please transfer [[P1V1]] no later than [[P1V2]].", chinese: "请不晚于[[P1V2]]转账[[P1V1]]。",
            wrongEN: ["Do not transfer [[P1V1]] by [[P1V2]]."], wrongZH: ["最迟于[[P1V2]]无需转账[[P1V1]]。"])
    }

    @Test func preservesCreditAndDirection() throws {
        try check(
            "Guthaben: 25,00 €", english: "Balance in your favour: [[P1V1]]", chinese: "账户余额：[[P1V1]]",
            wrongEN: ["Amount due: [[P1V1]]", "Outstanding balance: [[P1V1]]", "Debit: [[P1V1]]"],
            wrongZH: ["应付金额：[[P1V1]]", "欠款余额：[[P1V1]]", "借方余额：[[P1V1]]"])
        try check(
            "Frau Anna Meyer erhält 15,00 €.", english: "Ms [[P1V1]] will receive [[P1V2]].",
            chinese: "[[P1V1]]女士将收到[[P1V2]]。",
            wrongEN: ["Ms [[P1V1]] must pay [[P1V2]].", "Ms [[P1V1]] pays [[P1V2]]."],
            wrongZH: ["[[P1V1]]女士应支付[[P1V2]]。", "[[P1V1]]女士支付[[P1V2]]。"])
        try check(
            "Wir erstatten Ihnen 14,00 €.", english: "We will refund [[P1V1]] to your account.",
            chinese: "我们将向您退还[[P1V1]]。",
            wrongEN: ["You must refund us [[P1V1]].", "We will refund [[P1V1]] to the supplier."],
            wrongZH: ["您应向我们退还[[P1V1]]。", "我们将向供应商退还[[P1V1]]。"])
    }

    @Test func refundAndNoFurtherPaymentAreIndependent() throws {
        let row =
            "Wir erstatten Ihnen 96,00 EUR bis zum 29. Februar 2028. Sie müssen für die Schlüssel nichts mehr bezahlen."
        let refundEN = "We will refund [[P1V1]] to you by [[P1V2]]. "
        let refundZH = "我们将于最迟于[[P1V2]]向您退款[[P1V1]]。"
        let noPaymentEN = "You no longer have to pay anything for the keys."
        let noPaymentZH = "您无需再为钥匙支付任何费用。"
        try check(
            row, english: refundEN + noPaymentEN, chinese: refundZH + noPaymentZH,
            wrongEN: [
                "Please pay us [[P1V1]] by [[P1V2]]. " + noPaymentEN,
                "You must refund [[P1V1]] by [[P1V2]]. " + noPaymentEN,
                refundEN + "You still have to pay for the keys.",
                "We will refund [[P1V1]] no later than [[P1V2]]. You must pay for the keys.",
            ],
            wrongZH: [
                "请您最迟于[[P1V2]]向我们支付[[P1V1]]。" + noPaymentZH,
                "您必须最迟于[[P1V2]]退还[[P1V1]]。" + noPaymentZH,
                refundZH + "您还需要支付钥匙费用。",
                "我们不晚于[[P1V2]]退还[[P1V1]]。您仍需支付钥匙费用。",
            ])
        let protected = try protect(row)
        _ = try protected.restore(
            "[[P1V1]] will be refunded by [[P1V2]]. You owe nothing more for the keys.", target: .english)
        _ = try protected.restore("最迟于[[P1V2]]原路退回[[P1V1]]。钥匙不再收费。", target: .chinese)
        try check(
            "Die Rechnung ändert sich nicht. Sie haben nichts mehr zu zahlen.",
            english: "The invoice has not changed. No further payment is due.",
            chinese: "账单未变。您不用再付款。",
            wrongEN: ["The invoice has not changed. Payment is due."],
            wrongZH: ["账单未变。您需要付款。"])
    }

    @Test func incomingFundsFollowTheirOwnAmounts() throws {
        try check(
            "Wir erstatten Ihnen 96,00 EUR. Bitte überweisen Sie 18,40 EUR.",
            english: "[[P1V1]] will be credited to your account. Please transfer [[P1V2]].",
            chinese: "您将收到退款[[P1V1]]。请转账[[P1V2]]。",
            wrongEN: ["Please pay [[P1V1]]. We will refund [[P1V2]]."],
            wrongZH: ["请支付[[P1V1]]。我们将退还[[P1V2]]。"])
        try check(
            "Wir überweisen Ihnen 24,00 EUR.",
            english: "We will transfer [[P1V1]] to your account.", chinese: "我们将向您转账[[P1V1]]。",
            wrongEN: ["Please transfer [[P1V1]] to us."], wrongZH: ["请向我们转账[[P1V1]]。"])
    }

    @Test func acceptsEquivalentRefundAndDeadlineLanguage() throws {
        let refund = try protect("Wir erstatten Ihnen 10,00 €. Beachten Sie die Rechnung.")
        _ = try refund.restore(
            "We will refund the money ([[P1V1]]) to the original card. Refer to the invoice.", target: .english)
        _ = try refund.restore("我们将原路退回[[P1V1]]。请查看账单。", target: .chinese)
        let payment = try protect("Bitte zahlen Sie 10,00 €.")
        _ = try payment.restore("Do not forget to pay [[P1V1]].", target: .english)
        _ = try payment.restore("请勿忘记支付[[P1V1]]。", target: .chinese)
    }

    @Test func detectsGrossLossWithoutRequiringSentenceAlignment() throws {
        try check(
            "Rechnung für Strom und Wasser. Ihre Bankverbindung hat sich geändert. Eine neue Lastschrift ist erforderlich.",
            english: "Power and water bill. Your bank details changed, so we need a new direct debit.",
            chinese: "水电账单。银行信息已变更，需重新授权扣款。",
            wrongEN: ["Electricity bill.", "Invoice for electricity and water."],
            wrongZH: ["水电费账单。", "电费和水费的发票。"])
    }
}
