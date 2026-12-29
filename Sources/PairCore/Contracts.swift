import Foundation

public enum TargetLanguage: String, Sendable, CaseIterable {
    case chinese = "zh-Hans"
    case english = "en"
}

public enum ExportLayout: CaseIterable, Sendable {
    case sideBySide, translationOnly
}

public struct TextBlock: Sendable, Equatable {
    /// IDs must be unique across the document. Pages start at one.
    public let id: String
    public let page: Int
    public let text: String

    public init(id: String, page: Int, text: String) {
        self.id = id
        self.page = page
        self.text = text
    }
}

public enum PairProgress: Sendable, Equatable {
    case extracting(completed: Int, total: Int)
    case translating(completed: Int, total: Int)
    case rendering(completed: Int, total: Int)
}

public typealias ProgressSink = @Sendable (PairProgress) -> Void

public protocol Translator: Sendable {
    /// Return a nonblank translation for every ID or throw. Honor task cancellation.
    func translate(
        _ blocks: [TextBlock], target: TargetLanguage,
        progress: @escaping ProgressSink
    ) async throws -> [String: String]
}

public protocol ModelClient: Translator {
    func testConnection(target: TargetLanguage) async throws
}

package enum ConnectionSample {
    package static let sentence = "Bitte überweisen Sie bis zum 15. Mai 2030 genau 48,50 EUR."
}

/// Warnings carry one-based page numbers and counts without any document text.
public enum ConversionWarning: Equatable, Sendable {
    case rasterizedOriginal(page: Int)
    case noExtractableText(page: Int)
    case uncertainPosition(page: Int)
    case imagesOrAnnotations(page: Int)
    case unsafeLayout(page: Int, count: Int)
    case fieldMismatch(page: Int, count: Int)
    case unchangedText(page: Int, count: Int)
}

public struct Conversion: Sendable {
    public let pdf: Data
    public let warnings: [ConversionWarning]

    public init(pdf: Data, warnings: [ConversionWarning] = []) {
        self.pdf = pdf
        self.warnings = warnings
    }
}

public protocol PDFEngine: Sendable {
    /// Keep geometry private. Validate coverage before rendering. Never write files.
    func convert(
        _ source: Data, target: TargetLanguage, layout: ExportLayout, translator: any Translator,
        progress: @escaping ProgressSink
    ) async throws -> Conversion
}

/// A failed check carries no source text or model output.
public enum TranslationCheck: Error, Sendable, Equatable {
    case fields, content, meaning
}

public enum PairError: Error, Sendable, Equatable {
    case unavailable, invalidPDF, lockedPDF, noText, incomplete, renderFailed
    case unauthorized, unreachable, timedOut, rateLimited, server, invalidResponse, tooLarge
    case replyFormat(page: Int)
    case replyRows(page: Int)
    case rejectedBlock(page: Int, block: Int, check: TranslationCheck)
}
