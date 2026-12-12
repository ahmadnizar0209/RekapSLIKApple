// Rebuilds layout-preserving text (in the spirit of `pdftotext -layout`) from PDFium glyphs, so the
// iDeb patterns of the approved prototype apply unchanged (PoC LayoutText.swift, same algorithm):
// - one text line per baseline; pages joined with "\f"
// - characters closer than `joinGap` are one word (joins split words such as "Operat or")
// - words in one phrase are separated by one space, separate columns by two or more spaces
// - every column starts at a character position proportional to its x position, so a header line
//   and the value line below it line up (the address parser cuts the value line at header positions)
// - a vertical gap larger than a normal line pitch becomes one or more blank lines
//   (wrapped values stay on consecutive lines and are joined by the parsers)
import Foundation

public struct LayoutOptions: Sendable {
    public var joinGap = 0.15      // gap below this x height -> same word
    public var spaceGap = 1.0      // gap below this x height -> one space, else a column gap
    public var charWidth = 1.6     // points per text column (PoC sweep: stable up to 3.0)
    public var lineTol = 0.3       // baselines closer than this x height -> same line
    public var blankPitch = 1.75   // baseline step above this x height -> blank line(s)
    public var minPad = 2          // spaces at least between two columns
    public init() {}
}

public enum LayoutRebuilder {
    struct Line { var baseline: Double; var height: Double; var glyphs: [Glyph] }

    static func lines(_ page: PageGlyphs, _ o: LayoutOptions) -> [Line] {
        let gs = page.glyphs.sorted { $0.baseline < $1.baseline || ($0.baseline == $1.baseline && $0.x0 < $1.x0) }
        var out: [Line] = []
        for g in gs {
            let h = g.bottom - g.top
            if var last = out.last, abs(g.baseline - last.baseline) <= o.lineTol * max(h, last.height) {
                last.glyphs.append(g); last.height = max(last.height, h)
                out[out.count - 1] = last
            } else {
                out.append(Line(baseline: g.baseline, height: h, glyphs: [g]))
            }
        }
        for i in out.indices { out[i].glyphs.sort { $0.x0 < $1.x0 } }
        return out
    }

    /// Layout text of all pages, pages separated by "\f".
    public static func render(_ pages: [PageGlyphs], _ o: LayoutOptions = LayoutOptions()) -> String {
        // Left margin = the most common line start (labels sit there); anything within 3 pt of it,
        // or left of it (page footer), is column 0.
        let pageLines = pages.map { lines($0, o) }
        var starts: [Int: Int] = [:]
        for ls in pageLines { for l in ls { if let g = l.glyphs.first { starts[Int(g.x0.rounded()), default: 0] += 1 } } }
        let xmin = Double(starts.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key ?? 0)
        func column(_ x: Double) -> Int { x - xmin < 3 ? 0 : Int(((x - xmin) / o.charWidth).rounded()) }
        var text = ""
        for ls in pageLines {
            var prev: Line? = nil
            for line in ls {
                if let p = prev {
                    let step = line.baseline - p.baseline
                    let unit = max(p.height, line.height)
                    if step > o.blankPitch * unit {
                        let n = max(1, Int((step / unit / o.blankPitch).rounded(.down)))
                        text += String(repeating: "\n", count: min(n, 3))
                    }
                }
                var s = ""
                var count = 0
                var last: Glyph? = nil
                for g in line.glyphs {
                    let h = g.bottom - g.top
                    if let l = last {
                        let gap = g.x0 - l.x1
                        if gap < o.joinGap * h { }
                        else if gap < o.spaceGap * h { s += " "; count += 1 }
                        else {
                            let col = column(g.x0)
                            let pad = max(o.minPad, col - count)
                            s += String(repeating: " ", count: pad); count += pad
                        }
                    } else {
                        let col = column(g.x0)
                        s += String(repeating: " ", count: col); count += col
                    }
                    s.append(g.ch); count += 1
                    last = g
                }
                text += s + "\n"
                prev = line
            }
            text += "\u{0C}"
        }
        return text
    }
}
