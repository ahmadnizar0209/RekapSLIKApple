import Foundation
import pdfium

/// Reads an iDeb PDF with PDFium and rebuilds a fixed-pitch "layout" text, one string per page,
/// in the shape the Python prototype's regular expressions expect (the prototype read the
/// output of `pdftotext -layout`): words on one baseline share a line, words within a cell are
/// one space apart, separate cells at least two spaces apart, columns placed by x position so
/// a header and the values below it line up, and blank lines where the vertical gap is large.
enum PDFText {
    struct Glyph { var ch: Character; var x0: Double; var x1: Double; var base: Double; var fs: Double }
    struct Word { var text: String; var x0: Double; var x1: Double; var base: Double; var fs: Double }

    /// Points per text column. Smaller than any glyph advance at the iDeb font sizes, so a cell's
    /// text never runs into the column of the next cell.
    static var pitch = 2.0

    private static let initOnce: Void = { FPDF_InitLibrary() }()

    enum ReadError: Error { case cannotOpen(String) }

    /// Whole document as layout text, pages separated by form feed (like pdftotext).
    static func layoutText(path: String) throws -> String {
        _ = initOnce
        guard let doc = FPDF_LoadDocument(path, nil) else { throw ReadError.cannotOpen(path) }
        defer { FPDF_CloseDocument(doc) }
        var pages: [String] = []
        for i in 0..<FPDF_GetPageCount(doc) {
            guard let page = FPDF_LoadPage(doc, i) else { pages.append(""); continue }
            let h = Double(FPDF_GetPageHeightF(page))
            var glyphs: [Glyph] = []
            if let tp = FPDFText_LoadPage(page) {
                let n = FPDFText_CountChars(tp)
                glyphs.reserveCapacity(Int(max(0, n)))
                for k in 0..<max(0, n) {
                    let code = FPDFText_GetUnicode(tp, k)
                    if code == 0x0D || code == 0x0A || code == 0 { continue }
                    if FPDFText_IsGenerated(tp, k) == 1 && code != 0x20 { continue }
                    guard let sc = Unicode.Scalar(code) else { continue }
                    var l = 0.0, r = 0.0, b = 0.0, t = 0.0
                    FPDFText_GetCharBox(tp, k, &l, &r, &b, &t)
                    var ox = 0.0, oy = 0.0
                    FPDFText_GetCharOrigin(tp, k, &ox, &oy)
                    // Effective size: the font size times the vertical scale of the text matrix
                    // (Qt-made iDebs set a large font size and scale it down with the matrix).
                    var m = FS_MATRIX()
                    let scale = FPDFText_GetMatrix(tp, k, &m) != 0 ? Double(hypot(m.c, m.d)) : 1
                    let fs = FPDFText_GetFontSize(tp, k) * (scale > 0 ? scale : 1)
                    glyphs.append(Glyph(ch: Character(sc), x0: min(l, ox), x1: max(r, l), base: h - oy, fs: fs > 0 ? fs : 8))
                }
                FPDFText_ClosePage(tp)
            }
            FPDF_ClosePage(page)
            pages.append(layout(words(glyphs)))
        }
        return pages.map { $0 + "\u{0C}" }.joined()
    }

    /// Glyphs (in content order) into words: a space, a jump in x or a change of baseline ends a word.
    static func words(_ g: [Glyph]) -> [Word] {
        var out: [Word] = []
        var cur: Word? = nil
        func flush() { if let w = cur, !w.text.isEmpty { out.append(w) }; cur = nil }
        for c in g {
            if c.ch == " " || c.ch == "\u{A0}" { flush(); continue }
            if var w = cur {
                let gap = c.x0 - w.x1
                if abs(c.base - w.base) > 0.3 * w.fs || gap > 0.25 * w.fs || gap < -0.5 * w.fs {
                    flush()
                } else {
                    w.text.append(c.ch); w.x1 = max(w.x1, c.x1); cur = w; continue
                }
            }
            cur = Word(text: String(c.ch), x0: c.x0, x1: c.x1, base: c.base, fs: c.fs)
        }
        flush()
        return out
    }

    /// Words into lines of fixed-pitch text.
    static func layout(_ ws: [Word]) -> String {
        let left = ws.map(\.x0).min() ?? 0
        let sorted = ws.sorted { $0.base != $1.base ? $0.base < $1.base : $0.x0 < $1.x0 }
        var lines: [[Word]] = []
        for w in sorted {
            if let last = lines.last, let f = last.first, abs(w.base - f.base) <= 0.5 * f.fs {
                lines[lines.count - 1].append(w)
            } else {
                lines.append([w])
            }
        }
        var out = ""
        for (li, line) in lines.enumerated() {
            let ws = line.sorted { $0.x0 < $1.x0 }
            var s = ""
            var col = 0
            var prev: Word? = nil
            for w in ws {
                let target = Int(((w.x0 - left) / pitch).rounded(.down))
                let start: Int
                if let p = prev {
                    let gap = w.x0 - p.x1
                    start = gap < 1.2 * p.fs ? col + 1 : max(target, col + 2)
                } else {
                    start = target
                }
                if start > col { s += String(repeating: " ", count: start - col) }
                s += w.text
                col = start + w.text.count
                prev = w
            }
            out += s
            if li + 1 < lines.count {
                let f = line[0]
                let d = Int((lines[li + 1][0].base - f.base) / f.fs)
                out += String(repeating: "\n", count: min(5, max(1, d)))
            } else {
                out += "\n"
            }
        }
        return out
    }
}
