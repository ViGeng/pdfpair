import PDFKit
import PairCore

struct SpreadRenderer {
    let layout: PageLayout
    let target: TargetLanguage
    let exportLayout: ExportLayout
    var warnings = [ConversionWarning]()
    var translated = 0

    mutating func draw(_ page: PDFPage, into context: CGContext, answers: [String: String]) throws {
        guard let ref = page.pageRef else { throw PairError.renderFailed }
        let crop = layout.crop
        let rotated = ref.rotationAngle % 180 != 0
        let size = rotated ? CGSize(width: crop.height, height: crop.width) : crop.size
        let transform = ref.getDrawingTransform(
            .cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true)
        let originalWidth = exportLayout == .sideBySide ? size.width : 0
        var bounds = CGRect(x: 0, y: 0, width: originalWidth + size.width, height: size.height)
        let mediaBox = NSData(bytes: &bounds, length: MemoryLayout<CGRect>.size)
        context.beginPDFPage([kCGPDFContextMediaBox: mediaBox] as CFDictionary)
        defer { context.endPDFPage() }

        let annotations = page.annotations.filter(\.shouldDisplay)
        func original(_ destination: CGContext) {
            destination.saveGState()
            destination.clip(to: crop)
            destination.drawPDFPage(ref)
            for annotation in annotations {
                annotation.draw(with: .cropBox, in: destination)
            }
            destination.restoreGState()
        }
        let background = try Backdrop(crop: crop, draw: original)
        try Task.checkCancellation()
        let number = layout.number
        if exportLayout == .sideBySide {
            context.saveGState()
            context.concatenate(transform)
            context.clip(to: crop)
            // Clipping alone can leak off-crop glyphs into searches on the opposite half.
            if (layout.uncertain && crop != ref.getBoxRect(.mediaBox))
                || annotations.contains(where: { !crop.contains($0.bounds) })
            {
                try background.paint(in: context)
                warnings.append(.rasterizedOriginal(page: number))
            } else {
                original(context)
            }
            context.restoreGState()
        }

        if layout.blocks.isEmpty {
            warnings.append(.noExtractableText(page: number))
        } else {
            if layout.uncertain {
                warnings.append(.uncertainPosition(page: number))
            }
            if !annotations.isEmpty || Self.hasImages(ref) {
                warnings.append(.imagesOrAnnotations(page: number))
            }
        }
        let placements = try compose(on: background, answers: answers)
        let position = transform.concatenating(CGAffineTransform(translationX: originalWidth, y: 0))
        context.saveGState()
        context.concatenate(position)
        context.clip(to: crop)
        try background.paint(in: context)
        context.restoreGState()
        // Some readers ignore the current transform for ActualText spans.
        for placement in placements {
            try Task.checkCancellation()
            placement.draw(in: context, transform: position)
        }
    }

    private mutating func compose(on background: Backdrop, answers: [String: String]) throws -> [Typesetting] {
        let crop = layout.crop
        let number = layout.number
        var placements = [Typesetting]()
        var masks = [(CGRect, UInt32)]()
        var mismatches = 0
        var skipped = 0
        var unchanged = 0
        let contentEdge = layout.blocks.map { $0.bounds.maxX }.max() ?? crop.maxX
        let margin = max(contentEdge, crop.minX + crop.width * 0.75)
        for (index, block) in layout.blocks.enumerated() {
            try Task.checkCancellation()
            let source = block.text
            var value = source
            if let id = block.id {
                guard let answer = answers[id] else { throw PairError.incomplete }
                if answer.utf8.count > 16_384 {
                    skipped += 1
                    continue
                } else if try !preservesFields(in: source, translation: answer) {
                    mismatches += 1
                } else {
                    value = answer.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                    if value == source { unchanged += 1 }
                }
            }
            guard let style = block.lines.first,
                let color = background.background(at: style.bounds),
                block.lines.allSatisfy({ background.background(at: $0.bounds) == color }),
                !layout.blocks.indices.contains(where: {
                    $0 != index && layout.blocks[$0].bounds.intersects(block.bounds.insetBy(dx: 0.2, dy: 0.2))
                })
            else {
                skipped += 1
                continue
            }
            let bounds = block.bounds
            let limit = min(crop.maxX, margin + 2, expansionLimit(for: block))
            let header = style.bold && block.lines.count == 1 ? headerSpace(for: bounds) : nil
            let frame: CGRect
            if let header {
                frame = background.headerFrame(bounds, left: header.left, right: header.right, color: color)
            } else {
                let edge = background.rightEdge(of: bounds, limit: limit, background: color)
                frame = CGRect(x: bounds.minX, y: bounds.minY, width: edge - bounds.minX, height: bounds.height)
            }
            guard
                var placement = Typesetting.fit(
                    value, style: style, box: frame, alignRight: header?.alignRight ?? false)
            else {
                skipped += 1
                continue
            }
            if value != source && block.id != nil {
                translated += 1
                if placement.size < style.size, placement.lines.count == 1, header == nil,
                    block.lines.count == 1, contentEdge - bounds.maxX < 1,
                    let marker = pageMarker(
                        value, style: style, baseline: placement.lines[0].1.y, background: background, color: color
                    )
                {
                    placement = marker
                }
            }
            placements.append(placement)
            masks += block.lines.map { ($0.bounds, color) }
        }
        for (box, color) in masks { background.erase(box, with: color) }
        if skipped > 0 {
            warnings.append(.unsafeLayout(page: number, count: skipped))
        }
        if mismatches > 0 {
            warnings.append(.fieldMismatch(page: number, count: mismatches))
        }
        if unchanged > 0 {
            warnings.append(.unchangedText(page: number, count: unchanged))
        }
        return placements
    }

    private func expansionLimit(for block: LayoutBlock) -> CGFloat {
        block.bounds.maxX + max(block.lines[0].size * 6, block.bounds.width * 0.45)
    }

    // Only borrow space on an isolated bottom row. Reserve each neighbor's full translation width.
    private func pageMarker(
        _ text: String, style line: SourceLine, baseline: CGFloat, background: Backdrop, color: UInt32
    ) -> Typesetting? {
        let box = line.bounds
        let crop = layout.crop
        guard !layout.uncertain, box.minX > crop.midX, box.maxX > crop.minX + crop.width * 0.75,
            box.maxY < crop.minY + crop.height * 0.12,
            line.text.split(whereSeparator: \.isWhitespace).filter({ $0.allSatisfy(\.isNumber) }).count == 2
        else { return nil }
        let extra = 3 * line.size
        guard
            layout.blocks.allSatisfy({ other in
                other.bounds == box || other.bounds.minY > box.maxY + line.size
                    || (abs(other.bounds.midY - box.midY) < 2
                        && expansionLimit(for: other) < box.minX - extra - line.size)
            })
        else { return nil }

        let wider = box.union(box.offsetBy(dx: -extra, dy: 0))
        guard let fit = Typesetting.fit(text, style: line, box: wider, alignRight: true),
            fit.size == line.size, fit.lines.count == 1
        else { return nil }

        // The larger glyphs can also extend above and below the box at the existing baseline.
        let (row, point) = fit.lines[0]
        let origin = CGPoint(x: point.x, y: baseline)
        let ink = CTLineGetBoundsWithOptions(row, .useGlyphPathBounds).offsetBy(dx: origin.x, dy: origin.y)
        guard background.isClear(ink.insetBy(dx: -1, dy: -1), outside: box, color: color) else { return nil }
        return Typesetting(size: fit.size, string: fit.string, lines: [(row, origin)])
    }

    // Infer a header's alignment from the data below. Share blank gutters
    // between adjacent headers so neither can run over its neighbor.
    private func headerSpace(for box: CGRect) -> (left: CGFloat, right: CGFloat, alignRight: Bool)? {
        let row = layout.blocks.filter { abs($0.bounds.midY - box.midY) < 1.5 }
        guard row.count >= 3, row.allSatisfy({ $0.lines.count == 1 && $0.lines[0].bold }) else { return nil }
        let below = layout.blocks.map(\.bounds).filter {
            (box.midY - $0.midY) > box.height && (box.midY - $0.midY) < 6 * box.height
        }
        guard let leftDistance = below.map({ abs($0.minX - box.minX) }).min(),
            let rightDistance = below.map({ abs($0.maxX - box.maxX) }).min(),
            min(leftDistance, rightDistance) < box.height * 0.25
        else { return nil }
        let previous = row.map { $0.bounds.maxX }.filter { $0 < box.minX }.max() ?? box.minX
        let next = row.map { $0.bounds.minX }.filter { $0 > box.maxX }.min() ?? box.maxX
        // At the outer columns, expand toward the available interior gutter.
        let alignRight = previous < box.minX && (rightDistance < leftDistance || next == box.maxX)
        let left = alignRight ? min(box.minX, (previous + box.minX) / 2 + 3) : box.minX
        let right = alignRight ? box.maxX : max(box.maxX, (next + box.maxX) / 2 - 3)
        return (left, right, alignRight)
    }

    // Match complete dates in transport order. A digit comparison alone misses
    // English month changes and rejects the numeric month in Chinese.
    private func preservesFields(in source: String, translation: String) throws -> Bool {
        let dates = try NSRegularExpression(pattern: WrittenDate.pattern)
        var expected = ""
        var cursor = source.startIndex
        var remaining = translation[...]
        for match in dates.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
            guard let range = Range(match.range, in: source),
                let date = WrittenDate(String(source[range]))
            else { return false }
            let rendered = date.render(target)
            let parts = rendered.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
            let body = parts.joined(separator: target == .chinese ? #"\h*"# : #"\h+"#)
            let pattern = #"(?<!\d)"# + body + (rendered.last?.isNumber == true ? #"(?!\d)"# : "")
            guard let found = remaining.range(of: pattern, options: .regularExpression) else { return false }
            remaining = remaining[found.upperBound...]
            expected += source[cursor..<range.lowerBound] + rendered
            cursor = range.upperBound
        }
        expected += source[cursor...]
        return try Self.fields(expected) == Self.fields(translation)
    }

    private static func fields(_ text: String) throws -> [String] {
        let pattern = #"(?:[A-Z]{1,5}[-/]?)?(?:[-−–﹣－+＋]\s*)?\d+(?:[.,:/\-]\d+)*[A-Z]*|[€$£%]"#
        let expression = try NSRegularExpression(pattern: pattern)
        let source = text as NSString
        return expression.matches(in: text, range: NSRange(location: 0, length: source.length))
            .map { source.substring(with: $0.range) }.sorted()
    }

    private static func hasImages(_ page: CGPDFPage) -> Bool {
        var resources: CGPDFDictionaryRef?
        var objects: CGPDFDictionaryRef?
        guard let dictionary = page.dictionary,
            CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources,
            CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects
        else { return false }
        return CGPDFDictionaryGetCount(objects) > 0
    }
}
