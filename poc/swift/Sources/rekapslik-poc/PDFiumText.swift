// Glyph extraction with PDFium. Adapted (copied, not linked) from Rekap Rekening
// RKPDFReaderClient/InProcessPDFiumReader.swift: same calls, made synchronous for a CLI.
import Foundation
import pdfium

struct Glyph {
    var ch: Character
    var x0: Double, x1: Double      // loose box, left to right (points)
    var top: Double, bottom: Double // top-down coordinates (points)
    var baseline: Double            // top-down y of the glyph origin
    var size: Double                // font size
}

struct PageGlyphs { var width: Double; var height: Double; var glyphs: [Glyph] }

enum PDFiumError: Error { case cannotOpen(String, UInt) }

private let pdfiumInitialised: Bool = { FPDF_InitLibrary(); return true }()

enum PDFiumText {
    static func read(_ path: String) throws -> [PageGlyphs] {
        _ = pdfiumInitialised
        guard let doc = FPDF_LoadDocument(path, nil) else { throw PDFiumError.cannotOpen(path, FPDF_GetLastError()) }
        defer { FPDF_CloseDocument(doc) }
        var pages: [PageGlyphs] = []
        for pi in 0..<FPDF_GetPageCount(doc) {
            guard let page = FPDF_LoadPage(doc, pi) else { pages.append(PageGlyphs(width: 0, height: 0, glyphs: [])); continue }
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
                        code = 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00); i += 1
                    }
                    guard let sc = Unicode.Scalar(code) else { continue }
                    var r = FS_RECTF()
                    guard FPDFText_GetLooseCharBox(tp, i, &r) != 0 else { continue }
                    var ox = 0.0, oy = 0.0
                    FPDFText_GetCharOrigin(tp, i, &ox, &oy)
                    let fs = FPDFText_GetFontSize(tp, i)
                    glyphs.append(Glyph(ch: Character(sc), x0: Double(r.left), x1: Double(r.right),
                                        top: h - Double(max(r.top, r.bottom)), bottom: h - Double(min(r.top, r.bottom)),
                                        baseline: h - oy, size: fs))
                }
            }
            pages.append(PageGlyphs(width: w, height: h, glyphs: glyphs))
        }
        return pages
    }
}
