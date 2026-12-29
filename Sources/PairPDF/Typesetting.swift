import PDFKit

struct Typesetting {
    let size: CGFloat
    let string: NSAttributedString
    let lines: [(CTLine, CGPoint)]

    func draw(in context: CGContext, transform: CGAffineTransform) {
        context.textMatrix = .identity
        context.saveGState()
        defer { context.restoreGState() }
        let rotated = transform.a != 1
        context.textMatrix = CGAffineTransform(
            a: transform.a, b: transform.b, c: transform.c, d: transform.d, tx: 0, ty: 0)
        for (line, point) in lines {
            let origin = point.applying(transform)
            if !rotated {
                context.textPosition = origin
                CTLineDraw(line, context)
                continue
            }
            // Core Text rotates glyphs but leaves their advances horizontal.
            let range = CTLineGetStringRange(line)
            let source = string.string as NSString
            var index = range.location
            while index < range.location + range.length {
                let cluster = source.rangeOfComposedCharacterSequence(at: index)
                let advance = CTLineGetOffsetForStringIndex(line, index, nil)
                let glyph = CTLineCreateWithAttributedString(string.attributedSubstring(from: cluster))
                context.textPosition = CGPoint(x: point.x + advance, y: point.y).applying(transform)
                CTLineDraw(glyph, context)
                index = NSMaxRange(cluster)
            }
        }
    }

    static func fit(_ text: String, style: SourceLine, box: CGRect, alignRight: Bool = false) -> Self? {
        guard text.utf8.count <= 16_384 else { return nil }
        let minimum = min(style.size, max(7.5, style.size * 0.65))
        var size = style.size
        while true {
            let font = CTFontCreateWithName((style.bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
            let string = NSAttributedString(
                string: text, attributes: [.font: font, .foregroundColor: style.color])
            let typesetter = CTTypesetterCreateWithAttributedString(string)
            let step = size * 1.22
            var rows = [(CTLine, CGRect)]()
            var index = 0
            while index < string.length && CGFloat(rows.count) * step + size * 0.8 <= box.height {
                let length = CTTypesetterSuggestLineBreak(typesetter, index, box.width)
                guard length > 0 else { break }
                let line = CTTypesetterCreateLine(typesetter, CFRange(location: index, length: length))
                let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
                guard ink.width <= box.width + 0.1, ink.height <= step else { break }
                rows.append((line, ink))
                index += length
            }
            if index == string.length, let first = rows.first, let last = rows.last {
                let span = CGFloat(rows.count - 1) * step
                let height = span + first.1.maxY - last.1.minY
                if height <= box.height {
                    let top =
                        box.minY < style.bounds.minY && box.maxY > style.bounds.maxY
                        ? box.midY + height * 0.5
                        : min(box.maxY, max(box.minY + height, style.bounds.midY + first.1.height * 0.5))
                    let positions = rows.enumerated().map { row, value in
                        let point = CGPoint(
                            x: alignRight ? box.maxX - value.1.maxX : box.minX - value.1.minX,
                            y: top - first.1.maxY - CGFloat(row) * step)
                        return (value.0, point)
                    }
                    return Self(size: size, string: string, lines: positions)
                }
            }
            if size <= minimum { return nil }
            size = max(minimum, size - max(0.5, size * 0.05))
        }
    }
}
