import Foundation

/// Small styled .xlsx model: just what builder.py uses through openpyxl (fonts, solid fills,
/// alignment, thin/medium borders, number formats, merges, column widths, row heights,
/// gridlines off, landscape fit-to-width page setup and a print area).

struct XFont: Hashable { var name = "Calibri"; var size = 11.0; var bold = false; var italic = false; var color: String? = nil }
struct XAlign: Hashable { var h: String? = nil; var v: String? = nil; var indent = 0; var wrap = false }
struct XSide: Hashable { var style: String; var color: String }
struct XBorder: Hashable { var left: XSide? = nil; var right: XSide? = nil; var top: XSide? = nil; var bottom: XSide? = nil }
struct XStyle: Hashable {
    var font: XFont? = nil
    var fill: String? = nil
    var align: XAlign? = nil
    var border: XBorder? = nil
    var numFmt: String? = nil
}

enum XValue: Equatable {
    case text(String)
    case int(Int)
    case num(Double)
    case date(Day)
    case formula(String)   // without the leading "="
}

struct XCell { var value: XValue? = nil; var style = XStyle() }

final class XSheet {
    let title: String
    var cells: [Int: [Int: XCell]] = [:]
    var merges: [String] = []
    var colWidths: [String: Double] = [:]
    var rowHeights: [Int: Double] = [:]
    var showGridLines = true
    var landscapeFitToWidth = false
    var printArea: String? = nil

    init(title: String) { self.title = title }

    subscript(r: Int, c: Int) -> XCell {
        get { cells[r]?[c] ?? XCell() }
        set { cells[r, default: [:]][c] = newValue }
    }
    subscript(ref: String) -> XCell {
        get { let (r, c) = XSheet.parse(ref); return self[r, c] }
        set { let (r, c) = XSheet.parse(ref); self[r, c] = newValue }
    }
    func set(_ ref: String, _ v: XValue?) { let (r, c) = XSheet.parse(ref); set(r, c, v) }
    func set(_ r: Int, _ c: Int, _ v: XValue?) { var x = self[r, c]; x.value = v; self[r, c] = x }

    static func col(_ c: Int) -> String {
        var s = "", n = c
        while n > 0 { let m = (n - 1) % 26; s = String(UnicodeScalar(UInt8(65 + m))) + s; n = (n - 1) / 26 }
        return s
    }
    static func colIndex(_ letters: String) -> Int { letters.unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 } }
    static func parse(_ ref: String) -> (Int, Int) {
        let letters = ref.prefix { $0.isLetter }, digits = ref.dropFirst(letters.count)
        return (Int(digits)!, colIndex(String(letters)))
    }
    /// All (row, col) in "B2:Q2" or "B2".
    static func cellsIn(_ rng: String) -> [(Int, Int)] {
        let parts = rng.split(separator: ":").map(String.init)
        let (r0, c0) = parse(parts[0]), (r1, c1) = parse(parts.count > 1 ? parts[1] : parts[0])
        var out: [(Int, Int)] = []
        for r in r0...r1 { for c in c0...c1 { out.append((r, c)) } }
        return out
    }
}

final class XWorkbook {
    var sheets: [XSheet] = []

    func data() -> Data {
        // Style tables. Index 0 of each is the default, as Excel expects.
        var fonts: [XFont] = [XFont()]
        var fills: [String?] = [nil, nil]          // 0 none, 1 gray125 (reserved)
        var borders: [XBorder] = [XBorder()]
        var numFmts: [String: Int] = [:]
        var xfs: [XStyle] = [XStyle()]
        var xfIndex: [XStyle: Int] = [XStyle(): 0]
        let builtin: [String: Int] = ["General": 0, "0": 1, "0.00": 2, "#,##0": 3, "#,##0.00": 4, "0%": 9, "0.00%": 10, "@": 49]
        func styleId(_ s: XStyle) -> Int {
            if let i = xfIndex[s] { return i }
            xfs.append(s); xfIndex[s] = xfs.count - 1; return xfs.count - 1
        }
        func idx<T: Equatable>(_ list: inout [T], _ v: T) -> Int {
            if let i = list.firstIndex(of: v) { return i }
            list.append(v); return list.count - 1
        }

        var sheetXML: [String] = []
        for sh in sheets { sheetXML.append(sheetXml(sh, styleId)) }

        var xfXml = ""
        for s in xfs {
            let f = s.font.map { idx(&fonts, $0) } ?? 0
            let fl = s.fill.map { idx(&fills, Optional($0)) } ?? 0
            let b = s.border.map { idx(&borders, $0) } ?? 0
            var n = 0
            if let nf = s.numFmt {
                if let bi = builtin[nf] { n = bi } else {
                    if numFmts[nf] == nil { numFmts[nf] = 164 + numFmts.count }
                    n = numFmts[nf]!
                }
            }
            var x = "<xf numFmtId=\"\(n)\" fontId=\"\(f)\" fillId=\"\(fl)\" borderId=\"\(b)\" xfId=\"0\""
            if n != 0 { x += " applyNumberFormat=\"1\"" }
            if f != 0 { x += " applyFont=\"1\"" }
            if fl != 0 { x += " applyFill=\"1\"" }
            if b != 0 { x += " applyBorder=\"1\"" }
            if let a = s.align {
                x += " applyAlignment=\"1\"><alignment"
                if let h = a.h { x += " horizontal=\"\(h)\"" }
                if let v = a.v { x += " vertical=\"\(v)\"" }
                if a.wrap { x += " wrapText=\"1\"" }
                if a.indent > 0 { x += " indent=\"\(a.indent)\"" }
                x += "/></xf>"
            } else { x += "/>" }
            xfXml += x
        }
        var st = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">"#
        if !numFmts.isEmpty {
            st += "<numFmts count=\"\(numFmts.count)\">"
            for (k, v) in numFmts.sorted(by: { $0.value < $1.value }) { st += "<numFmt numFmtId=\"\(v)\" formatCode=\"\(esc(k))\"/>" }
            st += "</numFmts>"
        }
        st += "<fonts count=\"\(fonts.count)\">"
        for f in fonts {
            st += "<font>" + (f.bold ? "<b/>" : "") + (f.italic ? "<i/>" : "")
            st += "<sz val=\"\(fmt(f.size))\"/>" + (f.color.map { "<color rgb=\"FF\($0)\"/>" } ?? "")
            st += "<name val=\"\(esc(f.name))\"/><family val=\"2\"/></font>"
        }
        st += "</fonts><fills count=\"\(fills.count)\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill>"
        for f in fills.dropFirst(2) { st += "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"FF\(f!)\"/><bgColor indexed=\"64\"/></patternFill></fill>" }
        st += "</fills><borders count=\"\(borders.count)\">"
        for b in borders {
            func side(_ n: String, _ s: XSide?) -> String {
                guard let s else { return "<\(n)/>" }
                return "<\(n) style=\"\(s.style)\"><color rgb=\"FF\(s.color)\"/></\(n)>"
            }
            st += "<border>" + side("left", b.left) + side("right", b.right) + side("top", b.top) + side("bottom", b.bottom) + "<diagonal/></border>"
        }
        st += "</borders><cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
        st += "<cellXfs count=\"\(xfs.count)\">\(xfXml)</cellXfs>"
        st += "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles></styleSheet>"

        var z = ZipWriter()
        var ct = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>"#
        for i in sheets.indices { ct += "<Override PartName=\"/xl/worksheets/sheet\(i + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>" }
        ct += "</Types>"
        z.add("[Content_Types].xml", ct)
        z.add("_rels/.rels", #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#)
        var wb = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><bookViews><workbookView/></bookViews><sheets>"#
        var rels = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">"#
        var names = ""
        for (i, sh) in sheets.enumerated() {
            wb += "<sheet name=\"\(esc(sh.title))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>"
            rels += "<Relationship Id=\"rId\(i + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(i + 1).xml\"/>"
            if let pa = sh.printArea {
                let parts = pa.split(separator: ":").map { r -> String in
                    let (row, c) = XSheet.parse(String(r)); return "$\(XSheet.col(c))$\(row)"
                }
                names += "<definedName name=\"_xlnm.Print_Area\" localSheetId=\"\(i)\">'\(esc(sh.title.replacingOccurrences(of: "'", with: "''")))'!\(parts.joined(separator: ":"))</definedName>"
            }
        }
        wb += "</sheets>" + (names.isEmpty ? "" : "<definedNames>\(names)</definedNames>") + "<calcPr calcId=\"191029\" fullCalcOnLoad=\"1\"/></workbook>"
        rels += "<Relationship Id=\"rId\(sheets.count + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/></Relationships>"
        z.add("xl/workbook.xml", wb)
        z.add("xl/_rels/workbook.xml.rels", rels)
        z.add("xl/styles.xml", st)
        for (i, x) in sheetXML.enumerated() { z.add("xl/worksheets/sheet\(i + 1).xml", x) }
        return z.finish()
    }

    private func sheetXml(_ sh: XSheet, _ styleId: (XStyle) -> Int) -> String {
        var x = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">"#
        if sh.landscapeFitToWidth { x += "<sheetPr><pageSetUpPr fitToPage=\"1\"/></sheetPr>" }
        let maxR = sh.cells.keys.max() ?? 1
        let maxC = sh.cells.values.flatMap { $0.keys }.max() ?? 1
        x += "<dimension ref=\"A1:\(XSheet.col(maxC))\(maxR)\"/>"
        x += "<sheetViews><sheetView workbookViewId=\"0\"" + (sh.showGridLines ? "" : " showGridLines=\"0\"") + "/></sheetViews>"
        x += "<sheetFormatPr defaultRowHeight=\"15\"/>"
        if !sh.colWidths.isEmpty {
            x += "<cols>"
            for (k, w) in sh.colWidths.sorted(by: { XSheet.colIndex($0.key) < XSheet.colIndex($1.key) }) {
                let c = XSheet.colIndex(k)
                x += "<col min=\"\(c)\" max=\"\(c)\" width=\"\(fmt(w))\" customWidth=\"1\"/>"
            }
            x += "</cols>"
        }
        x += "<sheetData>"
        let rows = Set(sh.cells.keys).union(sh.rowHeights.keys).sorted()
        for r in rows {
            x += "<row r=\"\(r)\"" + (sh.rowHeights[r].map { " ht=\"\(fmt($0))\" customHeight=\"1\"" } ?? "") + ">"
            for (c, cell) in (sh.cells[r] ?? [:]).sorted(by: { $0.key < $1.key }) {
                let ref = "\(XSheet.col(c))\(r)"
                let s = styleId(cell.style)
                let sa = s == 0 ? "" : " s=\"\(s)\""
                switch cell.value {
                case nil: x += "<c r=\"\(ref)\"\(sa)/>"
                case .text(let t)?: x += "<c r=\"\(ref)\"\(sa) t=\"inlineStr\"><is><t xml:space=\"preserve\">\(esc(t))</t></is></c>"
                case .int(let i)?: x += "<c r=\"\(ref)\"\(sa)><v>\(i)</v></c>"
                case .num(let d)?: x += "<c r=\"\(ref)\"\(sa)><v>\(fmt(d))</v></c>"
                case .date(let d)?: x += "<c r=\"\(ref)\"\(sa)><v>\(d.serial)</v></c>"
                case .formula(let f)?: x += "<c r=\"\(ref)\"\(sa)><f>\(esc(f))</f></c>"
                }
            }
            x += "</row>"
        }
        x += "</sheetData>"
        if !sh.merges.isEmpty {
            x += "<mergeCells count=\"\(sh.merges.count)\">" + sh.merges.map { "<mergeCell ref=\"\($0)\"/>" }.joined() + "</mergeCells>"
        }
        x += "<pageMargins left=\"0.75\" right=\"0.75\" top=\"1\" bottom=\"1\" header=\"0.5\" footer=\"0.5\"/>"
        if sh.landscapeFitToWidth { x += "<pageSetup orientation=\"landscape\" fitToWidth=\"1\" fitToHeight=\"0\"/>" }
        return x + "</worksheet>"
    }
}

func esc(_ s: String) -> String {
    var o = ""
    o.reserveCapacity(s.utf8.count)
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

func fmt(_ d: Double) -> String {
    if d == d.rounded() && abs(d) < 1e15 { return String(Int(d)) }
    // 15 significant digits, as Excel keeps them (and as the Python preview wrote 0.1279).
    return String(format: "%.15g", d)
}
