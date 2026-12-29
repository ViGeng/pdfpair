import PDFKit
import PairCore

public struct DocumentEngine: PDFEngine {
    public init() {}

    public func convert(
        _ source: Data, target: TargetLanguage, layout exportLayout: ExportLayout = .sideBySide,
        translator: any Translator, progress: @escaping ProgressSink
    ) async throws -> Conversion {
        try Task.checkCancellation()
        guard source.count <= 64 * 1024 * 1024 else { throw PairError.tooLarge }
        guard let document = PDFDocument(data: source) else { throw PairError.invalidPDF }
        guard !document.isLocked, document.allowsCopying else { throw PairError.lockedPDF }
        let count = document.pageCount
        guard count > 0 else { throw PairError.invalidPDF }
        guard count <= 300 else { throw PairError.tooLarge }

        var pages = [PageLayout]()
        var requests = [TextBlock]()
        var textLength = 0
        progress(.extracting(completed: 0, total: count))
        for index in 0..<count {
            try Task.checkCancellation()
            let layout = try autoreleasepool {
                guard let page = document.page(at: index) else { throw PairError.invalidPDF }
                return try PageLayout(page: page, number: index + 1)
            }
            textLength += layout.blocks.reduce(0) { $0 + $1.text.utf8.count }
            guard textLength <= 2_000_000 else { throw PairError.tooLarge }
            pages.append(layout)
            requests += layout.blocks.compactMap { block in
                guard let id = block.id else { return nil }
                return TextBlock(id: id, page: index + 1, text: block.text)
            }
            progress(.extracting(completed: index + 1, total: count))
        }

        try Task.checkCancellation()
        guard !requests.isEmpty else { throw PairError.noText }
        let answers = try await translator.translate(requests, target: target, progress: progress)
        try Task.checkCancellation()
        guard answers.count == requests.count else { throw PairError.incomplete }
        var length = 0
        for request in requests {
            guard let value = answers[request.id],
                value.unicodeScalars.contains(where: {
                    !CharacterSet.whitespacesAndNewlines.contains($0)
                        && !CharacterSet.controlCharacters.contains($0)
                })
            else { throw PairError.incomplete }
            length += value.utf8.count
            guard length <= 8_000_000 else { throw PairError.tooLarge }
        }

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
            let context = CGContext(consumer: consumer, mediaBox: nil, nil)
        else { throw PairError.renderFailed }
        var warnings = [ConversionWarning]()
        var translated = 0
        progress(.rendering(completed: 0, total: count))
        for (index, layout) in pages.enumerated() {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else { throw PairError.renderFailed }
            try autoreleasepool {
                var renderer = SpreadRenderer(layout: layout, target: target, exportLayout: exportLayout)
                try renderer.draw(page, into: context, answers: answers)
                warnings += renderer.warnings
                translated += renderer.translated
            }
            guard data.length <= 128 * 1024 * 1024 else { throw PairError.tooLarge }
            progress(.rendering(completed: index + 1, total: count))
        }
        try Task.checkCancellation()
        guard translated > 0 else { throw PairError.incomplete }
        context.closePDF()
        try Task.checkCancellation()
        guard data.length <= 128 * 1024 * 1024 else { throw PairError.tooLarge }
        let result = data as Data
        guard let provider = CGDataProvider(data: result as CFData),
            CGPDFDocument(provider)?.numberOfPages == count
        else { throw PairError.renderFailed }
        return Conversion(pdf: result, warnings: warnings)
    }
}
