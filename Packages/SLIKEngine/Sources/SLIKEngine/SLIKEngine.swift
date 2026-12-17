// Engine facade. One call per job:
//   process(pdf, debtorType, progress, cancel) -> RekapDocument
//   merge(document, a, b)                      -> RekapDocument
//   write(document)                            -> xlsx bytes (after the read-back check)
//   renderPage(n)                              -> page image for the page viewer
// Pipeline: reader -> classify -> parse -> group -> rules -> checks. Failures are EngineError
// (M-901..M-905, type mismatch, cancel, reader crash). The engine never logs iDeb values.
import Foundation

public final class SLIKEngine: Sendable {
    public let source: any PDFTextSource
    /// Pages read per reader call: progress and cancel are checked between batches.
    let batchSize: Int

    public init(source: any PDFTextSource, batchSize: Int = 8) {
        self.source = source
        self.batchSize = max(1, batchSize)
    }

    /// Reads and processes an iDeb PDF. Runs off the main actor (the caller awaits it from a task).
    /// `chosen` is the debtor type the user picked; a different detected type throws `.typeMismatch`.
    public func process(pdf data: Data, fileName: String, chosen: DebtorType,
                        progress: @escaping @Sendable (EngineProgress) -> Void = { _ in },
                        cancel: CancelToken = CancelToken()) async throws -> RekapDocument {
        guard data.count <= EngineLimits.maxFileSize else { throw EngineError.fileTooLarge(data.count) }
        let total = try await source.open(data)
        guard total <= EngineLimits.maxPages else { throw EngineError.tooManyPages(total) }
        progress(EngineProgress(step: .readingPDF, page: 0, totalPages: total))

        var pages: [PageGlyphs] = []
        pages.reserveCapacity(total)
        var start = 0
        while start < total {
            if cancel.isCancelled { throw EngineError.cancelled }
            let end = min(total, start + batchSize)
            pages += try await source.readPages(start..<end)
            start = end
            progress(EngineProgress(step: .readingPDF, page: start, totalPages: total))
        }
        if cancel.isCancelled { throw EngineError.cancelled }
        guard pages.contains(where: { !$0.glyphs.isEmpty }) else { throw EngineError.noTextLayer }

        progress(EngineProgress(step: .readingFacilities, page: total, totalPages: total))
        let firstPage = pages.first.map { PageGlyphs(width: $0.width, height: $0.height, glyphs: []) }
        let text = LayoutRebuilder.render(pages)
        pages = []     // release glyph memory before parsing
        let doc = try Self.document(fromLayoutText: text, fileName: fileName, pageCount: total, fileSize: data.count,
                                    chosen: chosen, firstPage: firstPage, cancel: cancel)
        progress(EngineProgress(step: .preparingPreview, page: total, totalPages: total))
        return doc
    }

    /// Text -> document: classifier, parsers, D3-3 grouping, rules, flags. Public so tests can run it on
    /// fictitious layout text.
    public static func document(fromLayoutText text: String, fileName: String = "", pageCount: Int = 1, fileSize: Int? = nil,
                                chosen: DebtorType, firstPage: PageGlyphs? = nil,
                                cancel: CancelToken = CancelToken()) throws -> RekapDocument {
        let cls = try DocumentClassifier.classify(text: text, pages: firstPage.map { [$0] } ?? [])
        guard cls.debtorType == chosen else { throw EngineError.typeMismatch(detected: cls.debtorType) }
        if cancel.isCancelled { throw EngineError.cancelled }
        let ids = IdentityParser.parse(text, business: cls.debtorType == .badanUsaha)
        let facs = try FacilityParser.parse(text, isCancelled: { cancel.isCancelled })
        let identities = IdentityGrouper.group(ids.blocks, type: cls.debtorType)
        let part = DocumentClassifier.multiPart(text)
        return RekapDocument(debtorType: cls.debtorType, debtorName: ids.debtorName, identities: identities,
                             pengurus: ids.pengurus, facilities: RulesEngine.facilities(from: facs.records, identities: identities),
                             ringkasan: facs.ringkasan,
                             source: SourceInfo(fileName: fileName, pageCount: pageCount, fileSize: fileSize ?? text.utf8.count,
                                                format: cls.format, part: part?.part, partCount: part?.of))
    }

    /// Merges identity `b` into `a`; totals are recomputed from the facilities.
    public static func merge(_ doc: RekapDocument, _ a: Int, _ b: Int) -> RekapDocument { IdentityGrouper.merge(doc, a, b) }

    /// xlsx bytes for the document (with edits), after the read-back check.
    public static func write(_ doc: RekapDocument) throws -> Data { try XlsxWriter.write(doc) }

    /// Page image for the page viewer (1-based page number as shown in "Hal.").
    public func renderPage(_ page: Int, scale: Double = 2) async throws -> PageImage {
        try await source.renderPage(page - 1, scale: scale)
    }

    /// Releases the open document in the reader.
    public func close() async { await source.close() }
}
