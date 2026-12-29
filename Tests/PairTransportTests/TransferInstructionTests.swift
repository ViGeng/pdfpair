import PairCore
import Testing

@testable import PairTransport

struct TransferInstructionTests {
    private func protect(_ text: String) throws -> ProtectedRow {
        try #require(try ProtectedRow(TextBlock(id: "test", page: 1, text: text), ordinal: 7))
    }

    @Test func preservesTransferDetailsLocally() throws {
        let request = "Bitte überweisen Sie 480,00 EUR bis zum 18. April 2027."
        let details = " Geben Sie die Belegnummer BL-8042 als Verwendungszweck an."
        let row = try protect(request + details)
        #expect(
            row.localTranslation(.chinese) == "请最迟于 2027 年 4 月 18 日转账 480,00 EUR。请在汇款附言中注明凭证编号 BL-8042。")
        #expect(
            row.localTranslation(.english)
                == "Please transfer 480,00 EUR by 18 April 2027. Use document number BL-8042 as the payment reference.")
        let another = try protect("Bitte überweisen Sie 73,45 € bis zum 03.10.2029.")
        #expect(another.localTranslation(.english) == "Please transfer 73,45 € by 03.10.2029.")
    }

    @Test(arguments: [
        "Bitte überweisen Sie 100,00 EUR bis zum 19. April 2027. Nur wenn Sie zugestimmt haben.",
        "Bitte überweisen Sie 10,00 EUR nicht bis zum 23. März 2027.",
        "Bitte überweisen Sie 10,00 EUR bis zum 23. März 2027. Wir erstatten Ihnen 10,00 EUR.",
        "Bitte überweisen Sie bis zum 15. Mai 2030 genau 48,50 EUR.",
    ])
    func leavesConditionsAndOtherInstructionsIntact(_ text: String) throws {
        let row = try protect(text)
        for language in TargetLanguage.allCases { #expect(row.localTranslation(language) == nil) }
    }
}
