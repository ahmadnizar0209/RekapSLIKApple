// "Give me page text with positions / a page image": the protocol the engine reads through,
// the in-process implementation (iOS, and inside the macOS XPC service), and the compact binary
// codec used to send glyphs across the XPC boundary.
import Foundation

/// One character with its box, in top-down page coordinates (points).
public struct Glyph: Sendable, Hashable {
    public var scalar: UInt32
    public var x0: Double, x1: Double
    public var top: Double, bottom: Double
    public var baseline: Double
    public var size: Double
    public init(scalar: UInt32, x0: Double, x1: Double, top: Double, bottom: Double, baseline: Double, size: Double) {
        self.scalar = scalar; self.x0 = x0; self.x1 = x1; self.top = top; self.bottom = bottom
        self.baseline = baseline; self.size = size
    }
    public var ch: Character { Character(Unicode.Scalar(scalar) ?? "?") }
}

public struct PageGlyphs: Sendable, Hashable {
    public var width: Double
    public var height: Double
    public var glyphs: [Glyph]
    public init(width: Double, height: Double, glyphs: [Glyph]) { self.width = width; self.height = height; self.glyphs = glyphs }
}

/// A rendered page for the page viewer.
public struct PageImage: Sendable, Hashable {
    public var width: Int
    public var height: Int
    public var png: Data
    public init(width: Int, height: Int, png: Data) { self.width = width; self.height = height; self.png = png }
}

/// Reader of one PDF document at a time. `open` must be called before the other calls.
public protocol PDFTextSource: Sendable {
    /// Opens the PDF bytes and returns the page count. Throws EngineError.
    func open(_ data: Data) async throws -> Int
    /// Glyphs of pages in `range` (0-based).
    func readPages(_ range: Range<Int>) async throws -> [PageGlyphs]
    /// Page image (0-based page index).
    func renderPage(_ index: Int, scale: Double) async throws -> PageImage
    /// Releases the document.
    func close() async
}

/// PDFium in this process. Used on iOS and inside the RSPDFReader XPC service.
public actor InProcessPDFTextSource: PDFTextSource {
    #if canImport(pdfium)
    private var document: PDFiumDocument?
    #endif
    public init() {}

    public func open(_ data: Data) async throws -> Int {
        #if canImport(pdfium)
        document = nil
        let d = try PDFiumDocument(data: data)
        document = d
        return d.pageCount
        #else
        throw EngineError.readerUnavailable
        #endif
    }

    public func readPages(_ range: Range<Int>) async throws -> [PageGlyphs] {
        #if canImport(pdfium)
        guard let d = document else { throw EngineError.notIDeb }
        return range.clamped(to: 0..<d.pageCount).map { d.glyphs(page: $0) }
        #else
        throw EngineError.readerUnavailable
        #endif
    }

    public func renderPage(_ index: Int, scale: Double) async throws -> PageImage {
        #if canImport(pdfium)
        guard let d = document, (0..<d.pageCount).contains(index) else { throw EngineError.notIDeb }
        return try d.render(page: index, scale: scale)
        #else
        throw EngineError.readerUnavailable
        #endif
    }

    public func close() async {
        #if canImport(pdfium)
        document = nil
        #endif
    }
}

/// Compact little-endian binary form of [PageGlyphs] (exact Double values, so the layout is identical
/// on both sides of the XPC boundary).
public enum GlyphCodec {
    public static func encode(_ pages: [PageGlyphs]) -> Data {
        var out = Data()
        out.reserveCapacity(8 + pages.reduce(0) { $0 + 24 + $1.glyphs.count * 52 })
        put(&out, UInt32(pages.count))
        for p in pages {
            put(&out, p.width); put(&out, p.height); put(&out, UInt32(p.glyphs.count))
            for g in p.glyphs {
                put(&out, g.scalar)
                put(&out, g.x0); put(&out, g.x1); put(&out, g.top); put(&out, g.bottom); put(&out, g.baseline); put(&out, g.size)
            }
        }
        return out
    }

    public static func decode(_ data: Data) throws -> [PageGlyphs] {
        var r = Reader(bytes: [UInt8](data))
        let n = Int(try r.u32())
        guard n <= EngineLimits.maxPages else { throw EngineError.readerCrashed }
        var pages: [PageGlyphs] = []
        pages.reserveCapacity(n)
        for _ in 0..<n {
            let w = try r.f64(), h = try r.f64()
            let c = Int(try r.u32())
            guard c <= (r.bytes.count - r.pos) / 52 else { throw EngineError.readerCrashed }
            var gs: [Glyph] = []
            gs.reserveCapacity(c)
            for _ in 0..<c {
                gs.append(Glyph(scalar: try r.u32(), x0: try r.f64(), x1: try r.f64(), top: try r.f64(),
                                bottom: try r.f64(), baseline: try r.f64(), size: try r.f64()))
            }
            pages.append(PageGlyphs(width: w, height: h, glyphs: gs))
        }
        return pages
    }

    private static func put(_ d: inout Data, _ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
    private static func put(_ d: inout Data, _ v: Double) { withUnsafeBytes(of: v.bitPattern.littleEndian) { d.append(contentsOf: $0) } }

    private struct Reader {
        let bytes: [UInt8]
        var pos = 0
        mutating func u32() throws -> UInt32 {
            guard pos + 4 <= bytes.count else { throw EngineError.readerCrashed }
            var v: UInt32 = 0
            for k in 0..<4 { v |= UInt32(bytes[pos + k]) << (8 * UInt32(k)) }
            pos += 4; return v
        }
        mutating func f64() throws -> Double {
            guard pos + 8 <= bytes.count else { throw EngineError.readerCrashed }
            var v: UInt64 = 0
            for k in 0..<8 { v |= UInt64(bytes[pos + k]) << (8 * UInt64(k)) }
            pos += 8; return Double(bitPattern: v)
        }
    }
}
