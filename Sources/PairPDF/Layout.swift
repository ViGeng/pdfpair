import PDFKit
import PairCore

struct SourceLine {
    let text: String
    let bounds: CGRect
    let size: CGFloat
    let bold: Bool
    let color: CGColor

    var isField: Bool {
        if text.rangeOfCharacter(from: .letters) == nil { return true }
        if text.range(
            of: #"^(?:[\d.,+−\- /:()%€$]+(?:EUR|CHF|USD|kg|km|cm|m²|m³|%|kWh)?|(?:EUR|CHF|USD)\s*[-−+\d., ]+)$"#,
            options: .regularExpression) != nil
        {
            return true
        }
        if text.range(
            of: #"^\d+[.,\d]*\s*(?:m³|m²|kg|kWh)\s*[×x]\s*[-−+\d., ]+[€$]$"#, options: .regularExpression) != nil
        {
            return true
        }
        // Short references, invoice IDs and grouped account numbers stay on the device.
        return text.range(of: #"^(?=.*\d)[A-Z]{0,5}[- /.:]*\d[\dA-Z /.:\-]*$"#, options: .regularExpression) != nil
    }
}

struct LayoutBlock {
    let id: String?
    var lines: [SourceLine]
    var bounds: CGRect
    var text: String { lines.map(\.text).joined(separator: " ") }

    func continues(with line: SourceLine) -> Bool {
        guard id != nil, let last = lines.last, !line.isField,
            abs(line.bounds.minX - last.bounds.minX) < 3,
            abs(line.size - last.size) < 0.6, last.bold == line.bold,
            lines.count < 24
        else { return false }
        let distance = last.bounds.midY - line.bounds.midY
        return distance > 0.85 * last.size && distance < 1.7 * last.size
            && (last.text.count > 23 || last.text.hasSuffix(",") || last.text.hasSuffix("-"))
    }
}

struct PageLayout {
    let number: Int
    let crop: CGRect
    let blocks: [LayoutBlock]
    let uncertain: Bool

    init(page: PDFPage, number: Int) throws {
        self.number = number
        guard let ref = page.pageRef else { throw PairError.invalidPDF }
        let box = ref.getBoxRect(.cropBox).intersection(ref.getBoxRect(.mediaBox))
        guard !box.isEmpty, box.minX.isFinite, box.minY.isFinite else { throw PairError.invalidPDF }
        guard max(box.width, box.height) <= 3600, box.width * box.height <= 5_000_000 else {
            throw PairError.tooLarge
        }
        crop = box
        guard page.numberOfCharacters <= 80_000 else { throw PairError.tooLarge }
        let lines: [SourceLine]
        var issue = false
        let media = ref.getBoxRect(.mediaBox)
        if media != box {
            // PDFKit caches text against the initial crop. Reopen this page with the
            // full media box to detect hidden text, but only extract the visible area.
            guard let copy = page.copy() as? PDFPage else { throw PairError.invalidPDF }
            copy.setBounds(media, for: .cropBox)
            guard let data = copy.dataRepresentation, let document = PDFDocument(data: data),
                let full = document.page(at: 0)
            else { throw PairError.invalidPDF }
            guard full.numberOfCharacters <= 80_000 else { throw PairError.tooLarge }
            issue = full.numberOfCharacters != page.numberOfCharacters
        }
        lines = try Self.extract(page, in: box, issue: &issue)
        var groups = [LayoutBlock]()
        for line in lines {
            if let last = groups.last, last.continues(with: line) {
                let index = groups.count - 1
                groups[index].lines.append(line)
                groups[index].bounds = last.bounds.union(line.bounds)
            } else {
                let letterhead = groups.isEmpty && !issue && Self.hasLetterhead(lines, in: box)
                let id = line.isField || letterhead ? nil : "p\(number)-b\(groups.count + 1)"
                groups.append(LayoutBlock(id: id, lines: [line], bounds: line.bounds))
            }
        }
        blocks = issue ? groups : Self.readingOrder(groups, pageWidth: box.width)
        uncertain = issue
    }

    // A wordmark often leaves room for a logo to the left of the larger document title.
    private static func hasLetterhead(_ lines: [SourceLine], in crop: CGRect) -> Bool {
        guard let first = lines.first, first.bold, first.bounds.maxY > crop.maxY - crop.height * 0.1,
            first.bounds.midX < crop.midX, first.bounds.width < crop.width * 0.5,
            first.text.range(
                of: #"^\p{Lu}[\p{L}-]+(?:\h+(?:am|im|an der|zum|zur)\h+\p{Lu}[\p{L}-]+)?$"#,
                options: .regularExpression) != nil,
            let title = lines.dropFirst().first(where: { $0.bounds.midX < crop.midX })
        else { return false }
        let gap = first.bounds.minY - title.bounds.maxY
        return title.bold && title.size > first.size * 1.25 && title.bounds.minX + first.size < first.bounds.minX
            && gap > first.size && gap < 6 * first.size
    }

    // PDFKit may resume a paragraph column after visiting its neighbor. Keep
    // the original IDs and rectangles, changing only the shared traversal order.
    static func readingOrder(_ groups: [LayoutBlock], pageWidth: CGFloat) -> [LayoutBlock] {
        let headings = groups.indices.filter {
            groups[$0].id != nil && groups[$0].lines.count == 1 && groups[$0].lines[0].bold
        }
        for (start, other) in zip(headings, headings.dropFirst()) {
            let a = groups[start]
            let b = groups[other]
            let size = a.lines[0].size
            guard abs(a.bounds.midY - b.bounds.midY) < 2,
                abs(size - b.lines[0].size) < 1,
                b.bounds.minX - a.bounds.minX > pageWidth * 0.3,
                a.bounds.maxX < b.bounds.minX - size
            else { continue }

            var left = [a]
            var right = [b]
            var end = start + 1
            while end < groups.count {
                if end == other {
                    end += 1
                    continue
                }
                let block = groups[end]
                guard block.id != nil, block.lines.count > 1, let line = block.lines.first,
                    !line.bold, line.size < size
                else { break }
                let inLeft = abs(block.bounds.minX - a.bounds.minX) < 3
                let previous = inLeft ? left.last : right.last
                guard let previous,
                    inLeft ? block.bounds.maxX < b.bounds.minX - size : abs(block.bounds.minX - b.bounds.minX) < 3,
                    (0...5 * size).contains(previous.bounds.minY - block.bounds.maxY)
                else { break }
                if inLeft { left.append(block) } else { right.append(block) }
                end += 1
            }
            // Single-line cells, isolated labels and incomplete pairs retain PDFKit order.
            guard end > other, left.count >= 3, right.count >= 3,
                abs(left[1].bounds.maxY - right[1].bounds.maxY) < size,
                let bottom = groups[start..<end].map({ $0.bounds.minY }).min(),
                end == groups.count || groups[end].bounds.maxY < bottom - size
            else { continue }
            var ordered = groups
            ordered.replaceSubrange(start..<end, with: left + right)
            return ordered
        }
        return groups
    }

    private static func extract(_ page: PDFPage, in crop: CGRect, issue: inout Bool) throws -> [SourceLine] {
        guard let source = page.string as NSString? else { return [] }
        guard let selection = page.selection(for: crop) else {
            issue = source.length > 0
            return []
        }
        let styles = page.attributedString
        // PDFKit sometimes joins two cells at a leading sign without a space.
        // Split candidates here and rejoin them below unless geometry shows a gap.
        let words = try NSRegularExpression(pattern: #"\S+?(?=\s|[-−–﹣－+＋]\d|$)"#)
        let cells = try NSRegularExpression(pattern: #"\S+?(?=\s|[-−–﹣－+＋]\d|(?<=\p{Han})\p{Han}|$)"#)
        var lines = [SourceLine]()
        var covered = IndexSet()
        for line in selection.selectionsByLine() {
            try Task.checkCancellation()
            for index in 0..<line.numberOfTextRanges(on: page) {
                let range = line.range(at: index, on: page)
                guard range.location != NSNotFound, NSMaxRange(range) <= source.length else {
                    issue = true
                    continue
                }
                covered.insert(integersIn: range.location..<NSMaxRange(range))
                var segment: NSRange?
                var bounds = CGRect.null

                func flush() throws {
                    guard let segment else { return }
                    let text = source.substring(with: segment)
                    guard text.utf8.count <= 16_384, lines.count < 1500 else { throw PairError.tooLarge }
                    guard !bounds.isEmpty, crop.contains(bounds),
                        bounds.height >= 2, bounds.height <= 180,
                        !text.contains("\u{FFFD}"), !text.contains("\u{0000}")
                    else {
                        issue = true
                        return
                    }
                    var attributes: [NSAttributedString.Key: Any] = [:]
                    if let styles, styles.length == source.length {
                        attributes = styles.attributes(at: segment.location, effectiveRange: nil)
                    }
                    let font = attributes[.font] as? NSFont
                    let size = font?.pointSize ?? bounds.height
                    guard size.isFinite, size >= 2, size <= 180,
                        bounds.height < 1.9 * size
                    else {
                        issue = true
                        return
                    }
                    let color = (attributes[.foregroundColor] as? NSColor)?.usingColorSpace(.sRGB)?.cgColor
                    let bold = font?.fontDescriptor.symbolicTraits.contains(.bold) ?? false
                    lines.append(
                        SourceLine(text: text, bounds: bounds, size: size, bold: bold, color: color ?? .black))
                }

                // PDFKit may join Han cells without a space. Only examine individual characters
                // when the selection is unusually wide even for full-width text.
                var tokens = words
                if range.length > 1, let styles, styles.length == source.length,
                    let font = styles.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont,
                    line.bounds(for: page).width > CGFloat(range.length + 1) * font.pointSize
                {
                    tokens = cells
                }
                for match in tokens.matches(in: source as String, range: range) {
                    guard var word = page.selection(for: match.range)?.bounds(for: page), !word.isEmpty else {
                        issue = true
                        continue
                    }
                    var gap = 0.85 * max(bounds.height, word.height)
                    let start = match.range.location
                    if let styles, styles.length == source.length {
                        let signed = "-−–﹣－+＋".contains(source.substring(with: NSRange(location: start, length: 1)))
                        if signed, let font = styles.attribute(.font, at: start, effectiveRange: nil) as? NSFont {
                            // PDFKit can apply a taller CJK neighbor's line height to Latin digits.
                            gap = 0.55 * font.pointSize
                        }
                        if let current = segment, NSMaxRange(current) == start {
                            restoreGap(
                                at: start, page: page, styles: styles, gap: gap, signed: signed,
                                left: &bounds, right: &word)
                        }
                    }
                    if let current = segment, word.minX >= bounds.minX - 1,
                        word.minX - bounds.maxX < gap,
                        abs(word.midY - bounds.midY) <= bounds.height * 0.5
                    {
                        segment = NSUnionRange(current, match.range)
                        bounds = bounds.union(word)
                    } else {
                        try flush()
                        segment = match.range
                        bounds = word
                    }
                }
                try flush()
            }
        }
        if covered.count < source.length {
            for match in words.matches(in: source as String, range: NSRange(location: 0, length: source.length))
            where !covered.contains(match.range.location) {
                issue = true
                break
            }
        }
        return lines
    }

    // PDFKit distributes the blank space across the two adjacent selection
    // rectangles. The outer edges and the font advances still locate both glyphs.
    private static func restoreGap(
        at index: Int, page: PDFPage, styles: NSAttributedString, gap: CGFloat, signed: Bool, left: inout CGRect,
        right: inout CGRect
    ) {
        func glyph(at offset: Int) -> (box: CGRect, advance: CGFloat)? {
            let range = (styles.string as NSString).rangeOfComposedCharacterSequence(at: offset)
            guard let box = page.selection(for: range)?.bounds(for: page),
                let font = styles.attribute(.font, at: offset, effectiveRange: nil) as? NSFont
            else { return nil }
            let character = (styles.string as NSString).substring(with: range)
            return (box, (character as NSString).size(withAttributes: [.font: font]).width)
        }
        guard let last = glyph(at: index - 1), let next = glyph(at: index) else { return }
        // A single stretched Han character also touches a normal neighbor inside its own word.
        guard signed || (last.box.width > last.advance + gap / 4 && next.box.width > next.advance + gap / 4)
        else { return }
        let end = last.box.minX + last.advance
        let start = next.box.maxX - next.advance
        guard start - end >= gap,
            end > left.minX, start < right.maxX
        else { return }
        left.size.width = end - left.minX
        right = CGRect(x: start, y: right.minY, width: right.maxX - start, height: right.height)
    }
}
