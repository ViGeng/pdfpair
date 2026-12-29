import PairCore
import Testing

@testable import PairTransport

struct LocalLiteralTests {
    @Test(arguments: TargetLanguage.allCases)
    func keepsAddressLinesAndMeasurementsVerbatim(_ target: TargetLanguage) async throws {
        let lines = [
            "00000 Musterstadt", " 80331\u{a0}München ", "60311 Frankfurt am Main", "61348 Bad Homburg",
            "Herrn Max Müller", "Frau Dr. Lea König", "Lindenstraße 12a", "IBAN:",
            "420 ms", "8,2 W", "−3,5\u{202f}W", "275ms", "12,6 W",
        ]
        let client = TUMClient(apiKey: "") { _ in
            Issue.record("A standalone literal left the client.")
            throw PairError.unreachable
        }
        let blocks = lines.map { TextBlock(id: $0, page: 1, text: $0) }
        let actual = try await client.translate(blocks, target: target) { _ in }
        #expect(actual == Dictionary(uniqueKeysWithValues: zip(lines, lines)))
    }

    @Test(arguments: [
        "15000 Euro bezahlen", "15000 Euro", "15000 Tage", "15000 Zahlungen", "15000 EUR fällig",
        "15000 Kalendertage", "15000 Werktage", "15000 Arbeitstage",
        "00000 Musterstadt ist der Zielort.", "Frau Dr. Lea König zahlt.", "Rechnung", "Offener Betrag",
        "Maximal 420 ms", "8,2 W erforderlich", "420 Minuten", "420 MS",
    ])
    func keepsProseAndAmbiguousRowsTranslatable(_ source: String) throws {
        let block = TextBlock(id: "test", page: 1, text: source)
        let row = try #require(try ProtectedRow(block, ordinal: 1))
        for target in TargetLanguage.allCases {
            #expect(row.localTranslation(target) == nil)
        }
    }
}
