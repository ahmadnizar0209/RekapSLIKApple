// Minimal styled xlsx writer: what builder.py needs from openpyxl (fonts, fills, borders,
// alignment, number formats, merges, widths, heights, gridlines off, page setup, print area).
import Foundation

struct XFont: Hashable { var name = "Calibri"; var size = 11.0; var bold = false; var italic = false; var color: String? = nil }
struct XAlign: Hashable { var h: String? = nil; var v: String? = nil; var indent = 0; var wrap = false }
enum XBorder: Hashable { case none, box(String), bottom(String, String) }   // box(color thin); bottom(style, color)

struct XStyle: Hashable {
    var font: XFont? = nil
    var fill: String? = nil
    var align: XAlign? = nil
    var border: XBorder = .none
    var fmt: String? = nil
}

enum XValue { case text(String), int(Int), double(Double), date(Date), formula(String) }

final class XSheet {
    let name: String
    var values: [Int: [Int: XValue]] = [:]
    var styles: [Int: [Int: XStyle]] = [:]
    var widths: [String: Double] = [:]
    var heights: [Int: Double] = [:]
    var merges: [String] = []
    var showGridLines = true
    var landscape = false, fitToWidth: Int? = nil, fitToHeight: Int? = nil, fitToPage = false
    var printArea: String? = nil
    init(name: String) { self.name = name }

    func set(_ r: Int, _ c: Int, _ v: XValue?) {
        if let v { values[r, default: [:]][c] = v } else { values[r]?[c] = nil }
    }
    func style(_ r: Int, _ c: Int) -> XStyle { styles[r]?[c] ?? XStyle() }
    func setStyle(_ r: Int, _ c: Int, _ s: XStyle) { styles[r, default: [:]][c] = s }
    func modify(_ r: Int, _ c: Int, _ f: (inout XStyle) -> Void) { var s = style(r, c); f(&s); setStyle(r, c, s) }
}

enum XRef {
    static func col(_ c: Int) -> String {
        var s = "", n = c
        while n > 0 { let m = (n - 1) % 26; s = String(UnicodeScalar(UInt8(65 + m))) + s; n = (n - 1) / 26 }
        return s
    }
    static func colIndex(_ s: String) -> Int { s.unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 } }
    /// "B12" → (12, 2)
    static func parse(_ ref: String) -> (Int, Int) {
        let letters = ref.prefix { $0.isLetter }, digits = ref.dropFirst(letters.count)
        return (Int(digits)!, colIndex(String(letters)))
    }
    static func ref(_ r: Int, _ c: Int) -> String { col(c) + String(r) }
}

enum XlsxWriter {
    static func esc(_ s: String) -> String {
        var o = ""; o.reserveCapacity(s.count)
        for ch in s.unicodeScalars {
            switch ch {
            case "&": o += "&amp;"
            case "<": o += "&lt;"
            case ">": o += "&gt;"
            case "\"": o += "&quot;"
            default:
                if ch.value < 0x20 && ch != "\n" && ch != "\t" && ch != "\r" { continue }
                o.unicodeScalars.append(ch)
            }
        }
        return o
    }
    static func num(_ d: Double) -> String {
        if d == d.rounded() && abs(d) < 1e15 { return String(Int(d)) }
        return "\(d)"
    }
    static let excelEpoch: Date = {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        return c.date(from: DateComponents(year: 1899, month: 12, day: 30))!
    }()

    static func write(_ sheets: [XSheet], to url: URL) throws {
        // Style tables (index 0 = openpyxl defaults).
        var fonts: [XFont] = [XFont()]
        var fills: [String?] = [nil, nil]          // 0 none, 1 gray125
        var borders: [XBorder] = [.none]
        var numFmts: [String: Int] = [:]
        var xfs: [XStyle] = [XStyle()]
        var xfIndex: [XStyle: Int] = [XStyle(): 0]
        let builtin: [String: Int] = ["General": 0, "0": 1, "0.00": 2, "#,##0": 3, "#,##0.00": 4, "0%": 9, "0.00%": 10, "@": 49]
        func idx<T: Hashable>(_ arr: inout [T], _ v: T) -> Int { if let i = arr.firstIndex(of: v) { return i }; arr.append(v); return arr.count - 1 }
        func xf(_ s: XStyle) -> Int {
            if let i = xfIndex[s] { return i }
            xfs.append(s); xfIndex[s] = xfs.count - 1; return xfs.count - 1
        }
        var sst: [String] = [], sstIndex: [String: Int] = [:]
        func si(_ s: String) -> Int { if let i = sstIndex[s] { return i }; sst.append(s); sstIndex[s] = sst.count - 1; return sst.count - 1 }

        var zip = ZipWriter()
        var sheetXML: [String] = []
        for sh in sheets {
            var x = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
            x += #"<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">"#
            x += "<sheetPr><outlinePr summaryBelow=\"1\" summaryRight=\"1\"/>" + (sh.fitToPage ? "<pageSetUpPr fitToPage=\"1\"/>" : "") + "</sheetPr>"
            let rowsUsed = Set(sh.values.keys).union(sh.styles.keys).union(sh.heights.keys)
            let maxR = rowsUsed.max() ?? 1
            let maxC = (sh.values.values.flatMap(\.keys) + sh.styles.values.flatMap(\.keys)).max() ?? 1
            x += "<dimension ref=\"A1:\(XRef.ref(maxR, maxC))\"/>"
            x += "<sheetViews><sheetView workbookViewId=\"0\"" + (sh.showGridLines ? "" : " showGridLines=\"0\"") + "/></sheetViews>"
            x += "<sheetFormatPr baseColWidth=\"8\" defaultRowHeight=\"15\"/>"
            if !sh.widths.isEmpty {
                x += "<cols>"
                for (k, w) in sh.widths.sorted(by: { XRef.colIndex($0.key) < XRef.colIndex($1.key) }) {
                    let c = XRef.colIndex(k)
                    x += "<col min=\"\(c)\" max=\"\(c)\" width=\"\(num(w))\" customWidth=\"1\"/>"
                }
                x += "</cols>"
            }
            x += "<sheetData>"
            for r in rowsUsed.sorted() {
                x += "<row r=\"\(r)\"" + (sh.heights[r].map { " ht=\"\(num($0))\" customHeight=\"1\"" } ?? "") + ">"
                let cols = Set(sh.values[r]?.keys.map { $0 } ?? []).union(sh.styles[r]?.keys.map { $0 } ?? []).sorted()
                for c in cols {
                    let s = xf(sh.style(r, c))
                    let ref = XRef.ref(r, c)
                    let sa = s == 0 ? "" : " s=\"\(s)\""
                    switch sh.values[r]?[c] {
                    case nil: x += "<c r=\"\(ref)\"\(sa)/>"
                    case .text(let t): x += "<c r=\"\(ref)\"\(sa) t=\"s\"><v>\(si(t))</v></c>"
                    case .int(let i): x += "<c r=\"\(ref)\"\(sa) t=\"n\"><v>\(i)</v></c>"
                    case .double(let d): x += "<c r=\"\(ref)\"\(sa) t=\"n\"><v>\(num(d))</v></c>"
                    case .date(let d):
                        let serial = d.timeIntervalSince(excelEpoch) / 86400
                        x += "<c r=\"\(ref)\"\(sa) t=\"n\"><v>\(num(serial))</v></c>"
                    case .formula(let f): x += "<c r=\"\(ref)\"\(sa)><f>\(esc(String(f.dropFirst())))</f><v></v></c>"
                    }
                }
                x += "</row>"
            }
            x += "</sheetData>"
            if !sh.merges.isEmpty {
                x += "<mergeCells count=\"\(sh.merges.count)\">" + sh.merges.map { "<mergeCell ref=\"\($0)\"/>" }.joined() + "</mergeCells>"
            }
            x += "<pageMargins left=\"0.75\" right=\"0.75\" top=\"1\" bottom=\"1\" header=\"0.5\" footer=\"0.5\"/>"
            var ps = "<pageSetup"
            if sh.landscape { ps += " orientation=\"landscape\"" }
            if let w = sh.fitToWidth { ps += " fitToWidth=\"\(w)\"" }
            if let h = sh.fitToHeight { ps += " fitToHeight=\"\(h)\"" }
            x += ps + "/>"
            x += "</worksheet>"
            sheetXML.append(x)
        }

        // styles.xml
        for s in xfs.dropFirst() {
            if let f = s.font { _ = idx(&fonts, f) }
            if let fl = s.fill { _ = idx(&fills, fl) }
            _ = idx(&borders, s.border)
            if let f = s.fmt, builtin[f] == nil, numFmts[f] == nil { numFmts[f] = 164 + numFmts.count }
        }
        var st = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
        st += #"<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">"#
        if !numFmts.isEmpty {
            st += "<numFmts count=\"\(numFmts.count)\">"
            for (f, i) in numFmts.sorted(by: { $0.value < $1.value }) { st += "<numFmt numFmtId=\"\(i)\" formatCode=\"\(esc(f))\"/>" }
            st += "</numFmts>"
        }
        st += "<fonts count=\"\(fonts.count)\">"
        for f in fonts {
            st += "<font>" + (f.bold ? "<b val=\"1\"/>" : "") + (f.italic ? "<i val=\"1\"/>" : "")
            st += f.color.map { "<color rgb=\"00\($0)\"/>" } ?? (f == XFont() ? "<color theme=\"1\"/>" : "")   // openpyxl default font has theme colour 1
            st += "<sz val=\"\(num(f.size))\"/><name val=\"\(esc(f.name))\"/><family val=\"2\"/>"
            st += f.name == "Calibri" ? "<scheme val=\"minor\"/>" : ""
            st += "</font>"
        }
        st += "</fonts><fills count=\"\(fills.count)\"><fill><patternFill/></fill><fill><patternFill patternType=\"gray125\"/></fill>"
        for f in fills.dropFirst(2) { st += "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"00\(f!)\"/><bgColor indexed=\"64\"/></patternFill></fill>" }
        st += "</fills><borders count=\"\(borders.count)\">"
        for b in borders {
            switch b {
            case .none: st += "<border><left/><right/><top/><bottom/><diagonal/></border>"
            case .box(let c):
                let e = "style=\"thin\"><color rgb=\"00\(c)\"/>"
                st += "<border><left \(e)</left><right \(e)</right><top \(e)</top><bottom \(e)</bottom><diagonal/></border>"
            case .bottom(let s, let c):
                st += "<border><left/><right/><top/><bottom style=\"\(s)\"><color rgb=\"00\(c)\"/></bottom><diagonal/></border>"
            }
        }
        st += "</borders><cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
        st += "<cellXfs count=\"\(xfs.count)\">"
        for s in xfs {
            let fontId = s.font.map { fonts.firstIndex(of: $0)! } ?? 0
            let fillId = s.fill.map { f in fills.firstIndex { $0 == f }! } ?? 0
            let borderId = borders.firstIndex(of: s.border)!
            let fmtId = s.fmt.map { builtin[$0] ?? numFmts[$0]! } ?? 0
            st += "<xf numFmtId=\"\(fmtId)\" fontId=\"\(fontId)\" fillId=\"\(fillId)\" borderId=\"\(borderId)\" xfId=\"0\""
            if fmtId != 0 { st += " applyNumberFormat=\"1\"" }
            if fontId != 0 { st += " applyFont=\"1\"" }
            if fillId != 0 { st += " applyFill=\"1\"" }
            if borderId != 0 { st += " applyBorder=\"1\"" }
            if let a = s.align {
                st += " applyAlignment=\"1\"><alignment"
                if let h = a.h { st += " horizontal=\"\(h)\"" }
                if let v = a.v { st += " vertical=\"\(v)\"" }
                if a.wrap { st += " wrapText=\"1\"" }
                if a.indent > 0 { st += " indent=\"\(a.indent)\"" }
                st += "/></xf>"
            } else { st += "/>" }
        }
        st += "</cellXfs><cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles></styleSheet>"

        var ss = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
        ss += "<sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" count=\"\(sst.count)\" uniqueCount=\"\(sst.count)\">"
        for s in sst { ss += "<si><t xml:space=\"preserve\">\(esc(s))</t></si>" }
        ss += "</sst>"

        var wb = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
        wb += #"<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><bookViews><workbookView/></bookViews><sheets>"#
        for (i, sh) in sheets.enumerated() { wb += "<sheet name=\"\(esc(sh.name))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>" }
        wb += "</sheets>"
        let areas = sheets.enumerated().compactMap { i, sh in sh.printArea.map { (i, sh.name, $0) } }
        if !areas.isEmpty {
            wb += "<definedNames>"
            for (i, n, a) in areas {
                let parts = a.split(separator: ":").map { p -> String in let (r, c) = XRef.parse(String(p)); return "$\(XRef.col(c))$\(r)" }
                wb += "<definedName name=\"_xlnm.Print_Area\" localSheetId=\"\(i)\">'\(esc(n.replacingOccurrences(of: "'", with: "''")))'!\(parts.joined(separator: ":"))</definedName>"
            }
            wb += "</definedNames>"
        }
        wb += "<calcPr calcId=\"124519\" fullCalcOnLoad=\"1\"/></workbook>"

        var rels = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
        rels += #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">"#
        for i in sheets.indices { rels += "<Relationship Id=\"rId\(i + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(i + 1).xml\"/>" }
        let n = sheets.count
        rels += "<Relationship Id=\"rId\(n + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        rels += "<Relationship Id=\"rId\(n + 2)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings\" Target=\"sharedStrings.xml\"/>"
        rels += "</Relationships>"

        var ct = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n"
        ct += #"<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/><Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>"#
        for i in sheets.indices { ct += "<Override PartName=\"/xl/worksheets/sheet\(i + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>" }
        ct += "</Types>"

        let root = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"# + "\n" + #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#

        zip.add("[Content_Types].xml", ct)
        zip.add("_rels/.rels", root)
        zip.add("xl/workbook.xml", wb)
        zip.add("xl/_rels/workbook.xml.rels", rels)
        zip.add("xl/styles.xml", st)
        zip.add("xl/sharedStrings.xml", ss)
        for (i, x) in sheetXML.enumerated() { zip.add("xl/worksheets/sheet\(i + 1).xml", x) }
        try zip.finish().write(to: url, options: .atomic)
    }
}
