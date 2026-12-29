import Foundation

// Written dates become a single movable literal. The model never chooses a month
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
    package static let pattern: String = {
        let germanMonth = "(?:" + months.joined(separator: "|") + ")"
        let englishMonth = "(?:" + english.joined(separator: "|") + ")"
        let englishDay = #"(?:0?[1-9]|[12]\d|3[01])"#
        let forms = [
            #"(?:\d{1,2}\.\s+bis\s+einschließlich\s+)?\d{1,2}\.\s+\#(germanMonth)"#,
            #"\#(englishDay)\s+\#(englishMonth)"#,
            #"\#(englishMonth)\s+\#(englishDay),"#,
            // A malformed day must not leave a month and year that look like a separate date.
            #"(?<!\d\s)(?:\#(germanMonth)|\#(englishMonth))"#,
        ]
        let western = #"\b(?:"# + forms.joined(separator: "|") + #")\s+\d{4}\b"#
        // Chinese dates can touch surrounding words. An invalid day must not become a month-only match.
        let day = #"(?:0?[1-9]|[12][0-9]|3[01])\h*日"#
        let rangeEnd = #"(?:\h*至\h*\#(day)\h*（含首尾两日）|(?!\h*[至到–—~-]\h*\d{1,2}\h*日))"#
        let chinese =
            #"(?<![\dA-Za-z_])(?!0000)[0-9]{4}\h*年\h*(?:0?[1-9]|1[0-2])\h*月"#
            + #"(?:\h*\#(day)\#(rangeEnd)|(?!\h*\d))"#
        return "(?:" + western + "|" + chinese + ")"
    }()

    private let start: Substring?
    private let day: Substring?
    private let month: Int
    private let year: Substring

    package init?(_ value: String) {
        guard value.range(of: "^" + Self.pattern + "$", options: .regularExpression) != nil else { return nil }
        if value.contains("年") {
            let numbers = value.split(whereSeparator: { !$0.isASCII || !$0.isNumber })
            guard let index = Int(numbers[1]), (1...12).contains(index) else { return nil }
            year = numbers[0]
            month = index - 1
            start = numbers.count == 4 ? numbers[2].drop(while: { $0 == "0" }) : nil
            day = numbers.count > 2 ? numbers[numbers.count - 1].drop(while: { $0 == "0" }) : nil
            return
        }
        let parts = value.split(whereSeparator: \.isWhitespace)
        let monthFirst = parts.count == 3 && parts[1].hasSuffix(",")
        let name = String(monthFirst ? parts[0] : parts[parts.count - 2])
        guard let index = Self.months.firstIndex(of: name) ?? Self.english.firstIndex(of: name) else { return nil }
        start = parts.count == 6 ? parts[0].dropLast() : nil
        if monthFirst {
            day = parts[1].dropLast()
        } else if parts.count > 2 {
            let token = parts[parts.count - 3]
            day = token.hasSuffix(".") ? token.dropLast() : token
        } else {
            day = nil
        }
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
