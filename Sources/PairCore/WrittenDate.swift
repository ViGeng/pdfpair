import Foundation

// German dates become a single movable literal. The model never chooses a month
// or has to reverse separate year and day placeholders for Chinese.
package struct WrittenDate {
    private static let months = [
        "Januar", "Februar", "März", "April", "Mai", "Juni",
        "Juli", "August", "September", "Oktober", "November", "Dezember",
    ]
    private static let english = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]
    package static let pattern =
        #"\b(?:(?:\d{1,2}\.\s+bis\s+einschließlich\s+)?\d{1,2}\.\s+)?(?:"#
        + months.joined(separator: "|") + #")\s+\d{4}\b"#

    private let start: Substring?
    private let day: Substring?
    private let month: Int
    private let year: Substring

    package init?(_ value: String) {
        let parts = value.split(whereSeparator: \.isWhitespace)
        guard parts.count == 2 || parts.count == 3 || parts.count == 6,
            let index = Self.months.firstIndex(of: String(parts[parts.count - 2])),
            value.range(of: "^" + Self.pattern + "$", options: .regularExpression) != nil
        else { return nil }
        start = parts.count == 6 ? parts[0].dropLast() : nil
        day = parts.count == 2 ? nil : parts[parts.count - 3].dropLast()
        month = index
        year = parts[parts.count - 1]
    }

    package func render(_ target: TargetLanguage) -> String {
        switch target {
        case .chinese:
            let base = "\(year) 年 \(month + 1) 月"
            guard let day else { return base }
            if let start { return "\(base) \(start) 日至 \(day) 日（含首尾两日）" }
            return "\(base) \(day) 日"
        case .english:
            let base = "\(Self.english[month]) \(year)"
            guard let day else { return base }
            let end = "\(day) \(base)"
            if let start { return "\(start) \(Self.english[month]) to \(end) inclusive" }
            return end
        }
    }
}
