import Foundation
import PairCore

struct ProtectedRow {
    struct Input: Encodable {
        let id: String
        let page: Int
        let text: String
        let kinds: [String]
    }

    let block: TextBlock
    let input: Input
    private struct Literal {
        let marker: String
        let value: String
        let date: WrittenDate?

        func render(_ target: TargetLanguage) -> String {
            date?.render(target) ?? value
        }
    }

    private let literals: [Literal]
    private let sourceLetters: Int

    // Chinese prose often touches a date or an invoice ID without a word boundary.
    private static let identifier: String = {
        let letter = #"[\p{L}&&[^\p{Han}]]"#
        let part = #"(?:\#(letter)|[\d_])"#
        let stem = #"(?:\#(part)|[-/])*"#
        return #"(?:\b|(?<=\p{Han}))(?=\#(stem)\d)(?=\#(stem)\#(letter))\#(part)+(?:[./-]\#(part)+)*"#
    }()

    // Specific formats take priority over the general number rule. Keep the matched
    // substrings verbatim, including nonbreaking spaces and Unicode minus signs.
    private static let literal = try? NSRegularExpression(
        pattern: [
            WrittenDate.pattern,
            #"\b(?:https?://|www\.)[^\s<>]+|(?<![\w.+-])[\w.+-]+@[\w.-]+\.\p{L}+"#,
            #"(?<=Kundennummer: |Belegnummer: )[A-Z]{2,}\b(?![-/])"#,
            #"\b(?:\p{Lu}[\p{L}&.-]*\h+){1,4}(?:GmbH(?: & Co\. KG)?|AG|KG|UG|SE|e\.V\.)"#,
            #"(?<=\bHerr )\p{Lu}[\p{L}-]*(?:\h+\p{Lu}[\p{L}-]*)?"#,
            #"(?<=\bFrau )\p{Lu}[\p{L}-]*(?:\h+\p{Lu}[\p{L}-]*)?"#,
            #"\b(?:\p{Lu}[\p{L}-]*\h+){0,2}\p{Lu}[\p{L}-]*(?:straße|strasse|str\.|weg|platz|allee|gasse|Straße|Weg|Platz)\h+\d+[\p{L}]?(?:[-/]\d+)?"#,
            #"\bDE\d{2}(?:\h?\d{4}){4}\h?\d{2}\b"#,
            #"\b[A-Z]{2}\d{2}(?:\h?[A-Z0-9]{4}){2,7}(?:\h?[A-Z0-9]{1,3})?\b"#,
            identifier,
            #"\b[A-Z]{2,}(?:[-/][A-Z]+)+\b"#,
            #"(?:€\h*|EUR\h+)?(?:[+−–﹣－-]\h*)?\d+(?:[.,:/-]\d+|\h\d{3}\b)*(?:\h*(?:€|EUR\b|%|‰))?"#,
            #"\bEUR\b"#,
        ].joined(separator: "|"))

    // Five digits can also denote a quantity. Keep common amounts and durations translatable.
    private static func isPostalLine(_ source: String) -> Bool {
        source.matches(
            #"^\h*(?:D-)?[0-9]{5}\h+(?:(?:Bad|Sankt|Neu)\h+)?\p{Lu}\p{Ll}+(?:(?:-|\h+(?:am|im|an der|in der)\h+)\p{Lu}\p{Ll}+){0,2}\h*$"#
        )
            && !source.matches(
                #"\b(?:Euro|Cent|Zahlungen|Rechnungen|Stück|Personen|Sekunden|Minuten|Stunden|(?:Werk|Kalender|Arbeits)tage|Tage|Wochen|Monate|Jahre)\b"#
            )
    }

    init?(_ block: TextBlock, ordinal: Int) throws {
        let source = block.text
        if source.rangeOfCharacter(from: .letters) == nil { return nil }
        guard source.utf8.count <= 8192 else { throw PairError.tooLarge }
        if Self.isPostalLine(source) { return nil }
        if source.matches(#"^\h*(?:[+−-]\h*)?\d+(?:[.,]\d+)?\h*(?:[µμm]?s|[mkM]?W)\h*$"#) { return nil }
        if source.matches(#"^\s*BIC\s*:?\s*[A-Z]{6}[A-Z0-9]{2}(?:[A-Z0-9]{3})?\s*$"#) { return nil }
        if source.matches(
            #"^\s*(?:(?:Herrn?|Frau|Prof\.)(?:\h+Dr\.)?|Dr\.)\h+\p{Lu}[\p{L}-]+(?:\h+(?:von|van|de))?\h+\p{Lu}[\p{L}-]+\s*$"#
        ) {
            return nil
        }
        guard let regex = Self.literal, !source.contains("[["), !source.contains("]]") else {
            throw PairError.invalidResponse
        }
        let matches = regex.matches(in: source, range: NSRange(source.startIndex..., in: source))
        var items = [Literal]()
        var masked = ""
        var prose = ""
        var cursor = source.startIndex
        for match in matches {
            guard let range = Range(match.range, in: source) else { throw PairError.invalidResponse }
            let prefix = source[cursor..<range.lowerBound]
            let marker = "[[P\(ordinal)V\(items.count + 1)]]"
            masked += prefix + marker
            prose += prefix
            let value = String(source[range])
            items.append(Literal(marker: marker, value: value, date: WrittenDate(value)))
            cursor = range.upperBound
        }
        masked += source[cursor...]
        prose += source[cursor...]
        if prose.matches(#"^\s*(?:IBAN|BIC)\s*:?\s*$"#) { return nil }
        guard prose.rangeOfCharacter(from: .letters) != nil || items.contains(where: { $0.date != nil }) else {
            return nil
        }
        self.block = block
        self.input = Input(
            id: "r\(ordinal)", page: block.page, text: masked,
            kinds: items.map { $0.date == nil ? Self.kind($0.value) : "date" })
        self.literals = items
        self.sourceLetters = prose.filter(\.isLetter).count
    }

    func localTranslation(_ target: TargetLanguage) -> String? {
        if input.kinds == ["number"], let label = percentileLabel(target) { return label }
        if input.kinds.starts(with: ["amount", "date"]), let transfer = transferInstruction(target) {
            return transfer
        }
        if input.kinds == ["date", "time"],
            input.text.matches(#"^\s*\[\[P\d+V1\]\]\s+um\s+\[\[P\d+V2\]\]\s+Uhr\s*$"#)
        {
            return literals[0].render(target) + " " + literals[1].value
        }
        guard sourceLetters == 0 else { return nil }
        return literals.reduce(input.text) { text, literal in
            text.replacingOccurrences(of: literal.marker, with: literal.render(target))
        }
    }

    // Match the entire instruction so that a condition or exception never disappears.
    private func transferInstruction(_ target: TargetLanguage) -> String? {
        let request = "Bitte überweisen Sie \(literals[0].marker) bis zum \(literals[1].marker)."
        let amount = literals[0].value
        let deadline = literals[1].render(target)
        let chinese = target == .chinese
        let payment =
            chinese
            ? "请最迟于 \(deadline)转账 \(amount)。"
            : "Please transfer \(amount) by \(deadline)."
        if input.text == request { return payment }
        guard literals.count == 3, ["literal", "number"].contains(input.kinds[2]) else { return nil }
        let reference = literals[2]
        for (label, zh, en) in [
            ("Belegnummer", "凭证编号", "document number"),
            ("Rechnungsnummer", "发票编号", "invoice number"),
        ] where input.text == request + " Geben Sie die \(label) \(reference.marker) als Verwendungszweck an." {
            return payment
                + (chinese
                    ? "请在汇款附言中注明\(zh) \(reference.value)。"
                    : " Use \(en) \(reference.value) as the payment reference.")
        }
        return nil
    }

    // In a chart heading the full stop is an ordinal marker, not a sentence boundary.
    private func percentileLabel(_ target: TargetLanguage) -> String? {
        let marker = literals[0]
        guard let rank = Int(marker.value), (1...100).contains(rank),
            String(rank) == marker.value
        else { return nil }
        let suffix = marker.marker + ". Perzentil"
        let terms: (String, String)
        switch input.text {
        case suffix: terms = ("", "")
        case "Wartezeit im " + suffix: terms = ("等待时间的", " wait time")
        case "Latenz im " + suffix: terms = ("延迟的", " latency")
        case "Antwortzeit im " + suffix: terms = ("响应时间的", " response time")
        default: return nil
        }
        if target == .chinese { return "\(terms.0)第 \(rank) 百分位数" }
        let ordinal = NumberFormatter()
        ordinal.locale = Locale(identifier: "en_US")
        ordinal.numberStyle = .ordinal
        return ordinal.string(from: NSNumber(value: rank)).map { $0 + " percentile" + terms.1 }
    }

    private static func kind(_ value: String) -> String {
        if value == "EUR" { return "currency" }
        if value.contains("€") || value.contains("EUR") { return "amount" }
        if value.matches(#"^(?:\d{4}-\d{2}-\d{2}|\d{1,2}\.\d{1,2}\.\d{4})$"#) { return "date" }
        if value.matches(#"^\d{1,2}:\d{2}(?::\d{2})?$"#) { return "time" }
        if value.matches(#"^[A-Z]{2}\d{2}(?:\h?[A-Z0-9]){10,30}$"#) { return "IBAN" }
        if value.matches(#"^\d+$"#) { return "number" }
        return "literal"
    }

    func restore(_ output: String, target: TargetLanguage) throws(TranslationCheck) -> String {
        var rest = output[...]
        var restored = ""
        var prose = ""
        var matches: [(range: Range<String.Index>, index: Int)] = []
        var lastPosition = [String: String.Index]()
        for (index, literal) in literals.enumerated() {
            let kind = input.kinds[index]
            guard let range = output.range(of: literal.marker, options: .literal),
                range.lowerBound >= (lastPosition[kind] ?? output.startIndex)
            else {
                throw .fields
            }
            lastPosition[kind] = range.upperBound
            matches.append((range, index))
        }
        var previousKind: String?
        for (range, index) in matches.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            let value = literals[index].render(target)
            let prefix = rest[..<range.lowerBound]
            if input.kinds[index] == "date" {
                try checkDeadline(
                    literals[index].marker, prefix: String(prefix),
                    suffix: String(output[range.upperBound...]), target: target)
            }
            let dateSeparator =
                previousKind == "date" && input.kinds[index] == "date"
                && ["-", "–", "—"].contains(prefix.trimmingCharacters(in: .whitespacesAndNewlines))
            if !dateSeparator
                && (String(prefix).matches(#"[+−–±＋－-]\s*$"#)
                    || (previousKind != nil && String(prefix).matches(#"^[+−±＋－-]"#)))
            {
                throw .fields
            }
            restored += prefix + value
            prose += prefix + " "
            rest = rest[range.upperBound...]
            previousKind = input.kinds[index]
        }
        if previousKind != nil, let first = rest.first, "+-−±＋－".contains(first) {
            throw .fields
        }
        restored += rest
        prose += rest
        // A short, name-like echo still reaches the renderer's unchanged-text warning.
        let unchangedName =
            output == block.text
            && output.matches(#"^\p{Lu}[\p{Ll}-]+(?:\h+(?:(?:am|im|an der|zum|zur)\h+)?\p{Lu}[\p{Ll}-]+){0,2}$"#)
        // A single short label is especially unlikely to cover several full sentences.
        let paragraph = sourceLetters >= 50 && input.text.matches(#"[.!?]\s+[^.!?]+[.!?]\s+\S"#)
        let compressionLimit = paragraph ? (target == .chinese ? 7 : 4) : 16
        let letters = prose.filter(\.isLetter).count
        if paragraph, !prose.matches(#"[.!?。！？,，;；]\s*\S"#),
            letters * (target == .chinese ? 5 : 2) < sourceLetters
        {
            throw .content
        }
        guard !prose.contains("[["), !prose.contains("]]"),
            prose.rangeOfCharacter(from: .decimalDigits) == nil,
            !prose.contains(where: { "€$£¥%‰％".contains($0) }),
            !prose.matches(#"(?i)\bEUR\b"#)
        else { throw .fields }
        guard letters * compressionLimit >= sourceLetters,
            unchangedName || prose.matches(target == .chinese ? #"\p{Han}"# : #"[a-zA-Z]"#),
            !output.contains("…") || block.text.contains("…"),
            !output.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("...")
                || block.text.hasSuffix("...")
        else { throw .content }
        try checkPayments(output, target: target)
        try checkMeaning(prose, target: target)
        return restored.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func checkDeadline(_ marker: String, prefix: String, suffix: String, target: TargetLanguage)
        throws(TranslationCheck)
    {
        let escaped = NSRegularExpression.escapedPattern(for: marker)
        let paymentDue =
            target == .chinese
            && input.text.matches(#"(?i)\bpayment\s+(?:is\s+)?due\s+by\s+"# + escaped)
        let chineseDeadline = target == .english && input.text.matches(#"(?:最迟|最晚|不晚)于\s*"# + escaped)
        guard paymentDue || chineseDeadline || input.text.localizedCaseInsensitiveContains("bis zum " + marker)
        else { return }
        let inclusive =
            target == .chinese
            ? #"(最迟将?于|截至|不晚于|最晚将?于)\s*$"# : #"(?i)\b(by|no later than|on or before|through|until)\s*$"#
        let explicitDeadline =
            (paymentDue
                && (prefix.matches(#"(?:截止(?:日期?)?|到期日|最后期限|最[迟晚]应?[于在])\s*[为是：:]?\s*$"#)
                    || suffix.matches(#"^\s*(?:或之前|或更早|（含当日）)"#)))
            || (chineseDeadline
                && (prefix.matches(#"(?i)\b(?:due(?: on)?|deadline is)\s*$"#)
                    || suffix.matches(#"(?i)^\s+at the latest\b"#)))
        guard prefix.matches(inclusive) || explicitDeadline,
            !suffix.matches(#"^\s*日?前"#), !(paymentDue && suffix.matches(#"^\s*(?:之前|之后|以后|后)"#))
        else { throw .meaning }
    }

    // These are conservative omission checks for high-impact terms. They cannot
    // establish the overall semantic accuracy of a translation.
    private func checkMeaning(_ prose: String, target: TargetLanguage) throws(TranslationCheck) {
        for (source, chinese, english) in Self.guards where input.text.matches(source) {
            guard prose.matches(target == .chinese ? chinese : english) else {
                throw .meaning
            }
        }
        if input.text.matches(#"(?i)\b(?:nicht|kein(?:e|em|en|er|es)?)\b"#) {
            let negative =
                target == .chinese
                ? "不|未|无|非|没|免|勿|禁止"
                : #"(?i)\b(no|not|never|neither|without|none|cannot|insufficient|unchanged)\b|n['’]t\b"#
            let equivalent =
                target == .english && input.text.matches(#"(?i)\bänder\w*[^.!?]*\bnicht\b"#)
                && prose.matches(#"(?i)\b(?:stay|remain)\w* the same\b"#)
            guard equivalent || prose.matches(negative) else { throw .meaning }
            if input.text.matches(#"(?i)\b(?:nicht|kein\w*)\b[^.!?]*[.!?]\s+[^.!?]*\b(?:nicht|kein\w*)\b"#),
                !equivalent
            {
                guard let regex = try? NSRegularExpression(pattern: negative),
                    regex.numberOfMatches(in: prose, range: NSRange(prose.startIndex..., in: prose)) >= 2
                else { throw .meaning }
            }
        }
        try checkDurations(prose, target: target)
        if input.text.matches(
            #"(?i)\bnicht\s+(?:die\s+|der\s+|das\s+)?(?:Absendung|Versand|Absenden|Poststempel)\b"#)
        {
            let negatedReceipt =
                target == .chinese
                ? #"(?:而非|不是|不以|并非|而不是).{0,6}(?:收到|收件|收讫|送达|到达|签收)"#
                : #"(?i)\bnot (?:the )?(?:date of )?(?:receipt|delivery|arrival|received)\b"#
            guard !prose.matches(negatedReceipt) else { throw .meaning }
        }
    }

    // Line spacing can merge unrelated transactions. Use each amount's marker to
    // locate its own clause on both sides, even if the translation moves a date.
    private func checkPayments(_ output: String, target: TargetLanguage) throws(TranslationCheck) {
        let amounts = literals.indices.filter { input.kinds[$0] == "amount" }
        guard !amounts.isEmpty else {
            try checkDirection(input.text, output, target: target)
            return
        }
        let boundaries = ".!?;。！？；\n"
        let sourceClauses = input.text.split { boundaries.contains($0) }
        let translatedClauses = output.split { boundaries.contains($0) }
        for index in amounts {
            let marker = literals[index].marker
            guard let source = sourceClauses.first(where: { $0.contains(marker) }),
                let translation = translatedClauses.first(where: { $0.contains(marker) })
            else { throw .meaning }
            try checkDirection(String(source), String(translation), target: target)
        }
    }

    // A deadline such as "no later than" does not negate the payment.
    private func checkDirection(_ source: String, _ prose: String, target: TargetLanguage) throws(TranslationCheck) {
        let chinese = target == .chinese
        let paymentRequest =
            chinese && input.kinds.contains("amount")
            && source.matches(#"(?i)\bplease\s+(?:pay|transfer)\b"#)
        if paymentRequest {
            guard prose.matches("付|缴|交款|转账|汇款|打款|转款|划款|汇入|转入|结清|汇出|转出"),
                !prose.matches(#"退款|退还|返还|(?:勿|无[须需]|不[必要用得应需能])向"#)
            else { throw .meaning }
        }
        let germanRequest = source.matches(
            #"(?i)\b(?:zahlen Sie|überweisen Sie|zu zahlen|zu entrichten|Zahlung fällig)\b"#)
        let chineseRequest =
            target == .english
            && source.matches(#"请您?\s*(?:(?:最迟|最晚|不晚)于\s*\[\[P\d+V\d+\]\]\s*)?(?:付款|支付|转账|汇款)"#)
        if chineseRequest {
            guard prose.matches(#"(?i)\b(?:pay|payment|paid|transfer|send|remit|wire|settle)\b"#),
                !prose.matches(#"(?i)\b(?:refund\w*|reimburs\w*|(?:pay|transfer|send|remit|wire)\b[^.!?;]*\bto you)\b"#)
            else { throw .meaning }
        }
        if paymentRequest || germanRequest || chineseRequest,
            !source.matches(#"(?i)\b(?:nicht\w*|kein\w*|niemals|ohne)\b"#)
        {
            let negated =
                chinese
                ? #"(?:无[须需]|不[必要用得应需能再]|禁止|勿|请别|免于)\s*(?:您|再|进行)?\s*(?:付|支付|缴|转账|交款|汇款)"#
                : #"(?i)\b(?:no (?:payment|transfer|need to pay)|(?:not|never|cannot|\w+n['’]t)\s+(?:(?:need|required|have) to )?(?:pay|transfer|send|remit|make a payment)|payment is not (?:due|required))\b"#
            let reversed =
                chinese
                ? #"(?:我们|我方|本公司)(?:将|会)?(?:[向给][您你](?:支付|付款|转账)|支付给[您你])|[您你]将收到"#
                : #"(?i)\b(?:we(?: will| shall|['’]ll)? (?:pay|transfer to) you|you (?:will receive|will be paid))\b"#
            guard !prose.matches(negated), !prose.matches(reversed) else { throw .meaning }
        }
        if source.matches(#"(?i)\bGuthaben\s*[:：]?\s*(?:\[\[P\d+V\d+\]\])?[.!]?\s*$"#)
            || (input.kinds.contains("amount") && source.matches(#"(?i)\b(?:erhält|bekommt)\b"#))
        {
            let payable =
                chinese
                ? #"应付|应缴|欠款|未付|待付|借方|(?:需|须|应|请|女士|先生|您|你)(?:将)?(?:支付|付款|缴纳|转账)"#
                : #"(?i)\b(?:(?:amount|balance|payment) (?:due|payable)(?! to you)|outstanding balance|debit|debt|you owe|pays|(?:must|should|shall|to|please) pay)\b"#
            guard !prose.matches(payable) else { throw .meaning }
        }
        let refund = source.matches(#"(?i)\bwir\s+erstatten\s+Ihnen\b"#)
        if refund || source.matches(#"(?i)\bwir\s+überweisen\s+Ihnen\b"#) {
            if refund {
                let incoming =
                    chinese
                    ? #"退|返|报销|偿还|补偿|贷记|入账|[您你](?:将|会)?收到|[给向][您你]支付"#
                    : #"(?i)\b(?:refund\w*|reimburs\w*|repay\w*|repaid|return\w*|credit\w*|you(?: will|['’]ll)? (?:receive|get)|(?:pay|paid) (?:you|back))\b"#
                guard prose.matches(incoming) else { throw .meaning }
            }
            let instruction =
                chinese
                ? #"(?:请[您你]?|[您你](?:必须|应当|应|需(?:要)?|须))\s*(?:(?:最迟|最晚|不晚)?于\s*\[\[P\d+V\d+\]\]\s*)?(?:向我们|给我们)?(?:支付|付款|转账|汇款|退还|退款|退回|返还)"#
                : #"(?i)\b(?:you (?:must|should|shall|will|have to|need to)|please)\s+(?:pay|transfer|send|remit|refund|return|reimburse|repay)\b"#
            // A passive refund or a return to the original payment method can omit the addressee.
            let otherRecipient =
                chinese
                ? #"(?:向|给)(?!您|你|原|指定)[\p{Han}]{1,8}(?:退款|退还|返还|转账)|(?:退还|返还|转账)给(?!您|你|原|指定)\p{Han}"#
                : #"(?i)\b(?:refund|reimburs|repay|return|transfer)\w*\s+(?:us|them|him|her|[^.!?;]{0,65}?\bto (?:us|them|him|her|the (?![^.!?;]{0,30}\b(?:account|card|payment method)\b)\w+))\b"#
            guard !prose.matches(instruction), !prose.matches(otherRecipient) else { throw .meaning }
        }
    }

    // Written quantities do not pass through the digit mask. Check common short
    // deadlines against the translated unit so an unrelated number cannot satisfy it.
    private func checkDurations(_ prose: String, target: TargetLanguage) throws(TranslationCheck) {
        let words = input.text.lowercased().split { !$0.isLetter }
        for (number, unit) in zip(words, words.dropFirst()) {
            guard let count = Self.counts[String(number)] else { continue }
            let units: (chinese: String, english: String)
            switch unit {
            case "werktage", "werktagen": units = ("工作日|工作天", "(?:working|business) days")
            case "kalendertage", "kalendertagen": units = ("自然日|日历天|日历日", "calendar days")
            case "tage", "tagen": units = ("天|日", "days")
            case "wochen": units = ("周|星期", "weeks")
            case "monate", "monaten": units = ("月", "months")
            case "jahre", "jahren": units = ("年", "years")
            default: continue
            }
            let expected =
                target == .chinese
                ? #"(?<![一二两三四五六七八九十百])(?:\#(count.chinese))\s*个?\s*(?:\#(units.chinese))"#
                : #"(?i)\b\#(count.english)[\s-]+\#(units.english)\b"#
            guard prose.matches(expected) else { throw .meaning }
        }
    }

    private static let counts: [String: (chinese: String, english: String)] = [
        "zwei": ("两|二", "two"), "drei": ("三", "three"), "vier": ("四", "four"),
        "fünf": ("五", "five"), "sechs": ("六", "six"), "sieben": ("七", "seven"),
        "acht": ("八", "eight"), "neun": ("九", "nine"), "zehn": ("十", "ten"),
        "elf": ("十一", "eleven"), "zwölf": ("十二", "twelve"), "dreizehn": ("十三", "thirteen"),
        "vierzehn": ("十四", "fourteen"),
    ]

    private static let guards = [
        (#"(?i)\bKalendertag"#, "自然日|日历天|日历日", #"(?i)\bcalendar days?\b"#),
        (#"(?i)\bWerktag"#, "工作日|工作天", #"(?i)\b(working|business) days?\b"#),
        (#"(?i)\]\]\s*Tag(?:e|en)?\b"#, "日|天", #"(?i)\bdays?\b"#),
        (#"(?i)\]\]\s*Wochen?\b"#, "周|星期", #"(?i)\bweeks?\b"#),
        (#"(?i)\]\]\s*Monat(?:e|en)?\b"#, "月", #"(?i)\bmonths?\b"#),
        (#"(?i)\]\]\s*Jahr(?:e|en)?\b"#, "年", #"(?i)\byears?\b"#),
        (#"(?i)\bniemals\b"#, "决不|绝不|从不|不得|从未", #"(?i)\b(never|under no circumstances)\b"#),
        (#"(?i)\bnur wenn\b"#, "只有|仅当|仅在|唯有", #"(?i)\b(only (if|when|where|in)|unless)\b"#),
        (
            #"(?i)\b(?:überweisen|zahlen)\s+Sie\s+nichts\b"#, "勿|不要|无需|不得|不必|请别",
            #"(?i)\b(no|nothing|not|never|without)\b|n['’]t\b"#
        ),
        // A deadline such as "no later than" cannot stand in for the absence of a payment obligation.
        (
            #"(?i)\b(?:nichts\s+(?:mehr\s+)?(?:zu\s+)?(?:be)?zahlen|no\s+(?:further\s+)?payment\s+(?:is\s+)?required)\b|(?:无[须需]|不[必用])(?:实际)?(?:付款|支付|付费)"#,
            #"(?:无[须需]|不[必用需再]|免于)[^。！？；]{0,24}(?:付|缴|交款|交钱|费用|收费|欠款)|免费"#,
            #"(?i)(?:\b(?:no(?! later than)|nothing|not|never|without)|n['’]t)\b[^.!?;]{0,48}\b(?:pay\w*|charg\w*|fees?|costs?|due|owed?)\b|\b(?:(?:owe|pay) nothing|free of charge|payment is (?:not (?:required|needed)|unnecessary))\b"#
        ),
        (
            #"(?i)\b(?:do\s+not|don['’]t)\s+deduct\b|(?:勿|不要|不得|禁止)(?:再|重复|再次)?(?:扣减|扣除|抵扣|扣款)"#,
            #"(?:勿|不[要应可得必用需能]|别|禁止|无[须需])[^。！？；]{0,16}(?:扣|抵减|减去|减除)"#,
            #"(?i)\b(?:not|don['’]t|never|avoid|no)\s+(?:(?:be|further|double|again)\s+)?(?:deduct\w*|subtract\w*|offset\w*)\b"#
        ),
        (
            #"(?i)\b(außer|ausgenommen|es sei denn)\b"#, "除|例外|但|除非",
            #"(?i)\b(except|excluding|unless|apart from|other than|save for)\b"#
        ),
        (
            #"(?i)\b(Eingang|Zugang)\b(?=.{0,40}\b(Kündigung|Schreiben|Brief|Mitteilung|Erklärung))"#,
            "收|送达|到达|抵达", #"(?i)\b(receipt|receiv\w*|deliver\w*|arriv\w*)\b"#
        ),
        (#"(?i)\bKündigungsfrist"#, "通知期|通知期限|提前|解约期|解约期限", #"(?i)\bnotice\b"#),
        (
            #"(?i)\b(?:fristgerecht|rechtzeitig)\w*\b"#, "及时|按时|如期|按期|依期|期限内|期内|规定时间|准时",
            #"(?i)\b(timely|in time|on time|deadline|within|by the|due time|proper notice)\b"#
        ),
        (#"(?i)\bGutschrift"#, "贷|抵|退|返|入账|记账|结余|余额", #"(?i)\b(credit\w*|refund\w*|reimburs\w*)\b"#),
        (
            #"(?i)\b(?:zahlen Sie|überweisen Sie|zu zahlen|zu entrichten|Zahlung fällig)\b"#, "付|缴|交款|转账|汇款",
            #"(?i)\b(pay\w*|due|transfer\w*|remit\w*)\b"#
        ),
        (
            #"(?i)\bAbschläge(n)?\b"#, "预付|预缴|分期|预交|预收|暂付|垫付",
            #"(?i)\b(advance\w*|prepay\w*|instal{1,2}ments?|interim|payment[s]? on account)\b"#
        ),
        (
            #"(?i)\b(?:Gesamt)?(?:rück)?erstattung\b"#, "退|返|偿|报销|补偿",
            #"(?i)\b(refund\w*|reimburs\w*|repay\w*|compensat\w*|return\w*)\b"#
        ),
        (
            #"(?i)\b(?:Gesamterstattung|Erstattung\s+(?:insgesamt|gesamt)|gesamte\s+Erstattung)\b"#,
            "总|共|合计|全部|全额", #"(?i)\b(total|altogether|in all|overall|entire|full)\b"#
        ),
        (#"(?i)\bKundennummer\b"#, "客户|顾客|用户|客户号", #"(?i)\b(customer|client)\b"#),
        (
            #"(?i)\bBelegnummer\b"#, "凭证|单据|票据|收据|单号|发票|账单",
            #"(?i)\b(receipt|document|voucher|reference|invoice|record)\b"#
        ),
    ]
}

extension String {
    fileprivate func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }
}
