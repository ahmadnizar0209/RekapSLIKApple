// Own-copy PDFium C bridge: open from memory, detect password / unreadable files, page count,
// characters with positions, page bitmap for the page viewer. Enforces the 1,000-page and
// file-size limits. Glyph extraction is the PoC's PDFiumText.swift (adapted from Rekap Rekening),
// unchanged in what it reads.
//
// PDFium is not thread-safe: every call goes through one process-wide lock.
// Until the iOS slice exists (backlog B-06) this file compiles to a stub on iOS.
import Foundation
#if canImport(pdfium)
import pdfium
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Process-wide PDFium lock and one-time initialisation.
enum PDFiumLock {
    static let lock = NSLock()
    nonisolated(unsafe) private static var initialised = false
    static func run<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock(); defer { lock.unlock() }
        if !initialised { FPDF_InitLibrary(); initialised = true }
        return try body()
    }
}

/// One open PDF document. Keeps the bytes alive for PDFium (FPDF_LoadMemDocument64 does not copy).
public final class PDFiumDocument: @unchecked Sendable {
    private let bytes: UnsafeMutableRawBufferPointer
    private let doc: FPDF_DOCUMENT
    public let pageCount: Int

    /// Opens a PDF from memory. Throws EngineError for empty, unreadable, locked or oversized files.
    public init(data: Data) throws {
        guard !data.isEmpty else { throw EngineError.notIDeb }
        guard data.count <= EngineLimits.maxFileSize else { throw EngineError.fileTooLarge(data.count) }
        let buf = UnsafeMutableRawBufferPointer.allocate(byteCount: data.count, alignment: 16)
        _ = buf.initializeMemory(as: UInt8.self, from: data)
        let opened: (FPDF_DOCUMENT?, UInt) = PDFiumLock.run {
            let d = FPDF_LoadMemDocument64(buf.baseAddress, data.count, nil)
            return (d, d == nil ? FPDF_GetLastError() : 0)
        }
        guard let d = opened.0 else {
            buf.deallocate()
            throw opened.1 == UInt(FPDF_ERR_PASSWORD) ? EngineError.passwordProtected : EngineError.notIDeb
        }
        let n = PDFiumLock.run { Int(FPDF_GetPageCount(d)) }
        guard n <= EngineLimits.maxPages else {
            PDFiumLock.run { FPDF_CloseDocument(d) }
            buf.deallocate()
            throw EngineError.tooManyPages(n)
        }
        guard n > 0 else {
            PDFiumLock.run { FPDF_CloseDocument(d) }
            buf.deallocate()
            throw EngineError.notIDeb
        }
        bytes = buf; doc = d; pageCount = n
    }

    deinit {
        PDFiumLock.run { FPDF_CloseDocument(doc) }
        bytes.deallocate()
    }

    /// Characters with positions for one page (0-based index).
    public func glyphs(page pi: Int) -> PageGlyphs {
        PDFiumLock.run {
            guard let page = FPDF_LoadPage(doc, Int32(pi)) else { return PageGlyphs(width: 0, height: 0, glyphs: []) }
            defer { FPDF_ClosePage(page) }
            let h = Double(FPDF_GetPageHeightF(page)), w = Double(FPDF_GetPageWidthF(page))
            var glyphs: [Glyph] = []
            if let tp = FPDFText_LoadPage(page) {
                defer { FPDFText_ClosePage(tp) }
                let n = FPDFText_CountChars(tp)
                glyphs.reserveCapacity(Int(max(n, 0)))
                var i: Int32 = 0
                while i < n {
                    defer { i += 1 }
                    if FPDFText_IsGenerated(tp, i) == 1 { continue }
                    var code = FPDFText_GetUnicode(tp, i)
                    if code == 0 || code == 0x0D || code == 0x0A || code == 0x20 || code == 0x09 || code == 0xA0 { continue }
                    // Surrogate pair: PDFium returns UTF-16 units.
                    if code >= 0xD800 && code < 0xDC00, i + 1 < n {
                        let lo = FPDFText_GetUnicode(tp, i + 1)
                        code = 0x10000 + ((code - 0xD800) << 10) + (lo &- 0xDC00); i += 1
                    }
                    guard let sc = Unicode.Scalar(code) else { continue }
                    var r = FS_RECTF()
                    guard FPDFText_GetLooseCharBox(tp, i, &r) != 0 else { continue }
                    var ox = 0.0, oy = 0.0
                    FPDFText_GetCharOrigin(tp, i, &ox, &oy)
                    let fs = FPDFText_GetFontSize(tp, i)
                    glyphs.append(Glyph(scalar: sc.value, x0: Double(r.left), x1: Double(r.right),
                                        top: h - Double(max(r.top, r.bottom)), bottom: h - Double(min(r.top, r.bottom)),
                                        baseline: h - oy, size: fs))
                }
            }
            return PageGlyphs(width: w, height: h, glyphs: glyphs)
        }
    }

    /// Page bitmap as PNG for the page viewer. `scale` 2 = 144 dpi.
    public func render(page pi: Int, scale: Double) throws -> PageImage {
        let rendered: (Int, Int, [UInt8])? = PDFiumLock.run {
            guard let page = FPDF_LoadPage(doc, Int32(pi)) else { return nil }
            defer { FPDF_ClosePage(page) }
            let w = max(1, Int(Double(FPDF_GetPageWidthF(page)) * scale))
            let h = max(1, Int(Double(FPDF_GetPageHeightF(page)) * scale))
            guard w * h <= 40_000_000, let bmp = FPDFBitmap_Create(Int32(w), Int32(h), 1) else { return nil }
            defer { FPDFBitmap_Destroy(bmp) }
            FPDFBitmap_FillRect(bmp, 0, 0, Int32(w), Int32(h), 0xFFFF_FFFF)
            FPDF_RenderPageBitmap(bmp, page, 0, 0, Int32(w), Int32(h), 0, Int32(FPDF_ANNOT))
            let stride = Int(FPDFBitmap_GetStride(bmp))
            guard let base = FPDFBitmap_GetBuffer(bmp) else { return nil }
            var out = [UInt8](repeating: 0, count: w * h * 4)
            for y in 0..<h {
                let src = base.advanced(by: y * stride).assumingMemoryBound(to: UInt8.self)
                out.withUnsafeMutableBufferPointer { dst in
                    dst.baseAddress!.advanced(by: y * w * 4).update(from: src, count: w * 4)
                }
            }
            return (w, h, out)
        }
        guard let (w, h, pixels) = rendered else { throw EngineError.notIDeb }
        // PDFium BGRA, premultiplied (opaque here) -> CGImage -> PNG.
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info, provider: provider,
                                  decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { throw EngineError.notIDeb }
        let png = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil) else { throw EngineError.notIDeb }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw EngineError.notIDeb }
        return PageImage(width: w, height: h, png: png as Data)
    }
}
#endif
