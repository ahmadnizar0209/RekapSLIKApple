// Writes the RekapSLIK workbook: one sheet per identity ("SLIK Individu", "SLIK Individu (2)", ... or
// "SLIK BadanHukum"), laid out exactly as TemplateOutput.xlsx (the layout is generated in code by the
// PoC builder, which reproduces the template cell for cell; XlsxWriterTests checks it against the
// template file). Numbers and dates are typed values with the template formats; edited cells get the
// "edited" fill; text that starts with =, +, - or @ is stored as a shared string with quotePrefix,
// so it is never run as a formula. After zipping, the file is read back and every written cell is
// compared with what was meant to be written; only a matching file is returned.
import Foundation

// MARK: - Sheet model (PoC Xlsx.swift)

struct XFont: Hashable { var name = "Calibri"; var size = 11.0; var bold = false; var italic = false; var color: String? = nil }
struct XAlign: Hashable { var h: String? = nil; var v: String? = nil; var indent = 0; var wrap = false }
enum XBorder: Hashable { case none, box(String), bottom(String, String) }   // box(color thin); bottom(style, color)

struct XStyle: Hashable {
    var font: XFont? = nil
    var fill: String? = nil
    var align: XAlign? = nil
    var border: XBorder = .none
    var fmt: String? = nil
    var quotePrefix = false
}

enum XValue: Hashable { case text(String), int(Int), decimal(Decimal), double(Double), date(Date), formula(String) }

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
    /// "B12" -> (12, 2)
    static func parse(_ ref: String) -> (Int, Int) {
        let letters = ref.prefix { $0.isLetter }, digits = ref.dropFirst(letters.count)
        return (Int(digits) ?? 1, colIndex(String(letters)))
    }
    static func ref(_ r: Int, _ c: Int) -> String { col(c) + String(r) }
}

// MARK: - Public writer

public enum XlsxWriter {
    public static let flagFill = "FFF6DB"
    public static let editedFill = "E6E1FB"

    /// Workbook bytes for the document, after the read-back check.
    public static func write(_ doc: RekapDocument) throws -> Data {
        let sheets = layout(doc)
        let data = package(sheets)
        try verify(data, sheets: sheets)
        return data
    }

    /// Sheet names the workbook will have.
    public static func sheetNames(_ doc: RekapDocument) -> [String] {
        let base = doc.debtorType == .badanUsaha ? "SLIK BadanHukum" : "SLIK Individu"
        return doc.identities.indices.map { base + ($0 == 0 ? "" : " (\($0 + 1))") }
    }

    /// True when `text` would be read as a formula by a spreadsheet if typed in.
    public static func needsQuotePrefix(_ text: String) -> Bool {
        guard let c = text.first else { return false }
        return c == "=" || c == "+" || c == "@" || (c == "-" && text.count > 1)
    }

    // MARK: layout (PoC Builder.build + Builder.write)

    static let F = "Aptos Narrow"
    static let NAVY = "1F3864", TEAL = "2E75B6", LIGHT = "EAF1FB", GRID = "D0D7E2", ZEBRA = "F7F9FC", GREY = "595959"

    static func cells(_ rng: String) -> [(Int, Int)] {
        let p = rng.split(separator: ":").map { XRef.parse(String($0)) }
        let (r0, c0) = p[0], (r1, c1) = p.count > 1 ? p[1] : p[0]
        return (r0...r1).flatMap { r in (c0...c1).map { (r, $0) } }
    }

    /// Template layout with N facility rows and P pengurus rows; returns the facility section row.
    @discardableResult
    static func build(_ ws: XSheet, bh: Bool, N: Int = 5, P: Int = 3) -> Int {
        let widths: [(String, Double)] = [("A", 2), ("B", 6), ("C", 30), ("D", 16), ("E", 18), ("F", 10), ("G", 16), ("H", 18), ("I", 16),
                                          ("J", 16), ("K", 11), ("L", 12), ("M", 12), ("N", 17), ("O", 12), ("P", 26), ("Q", 12), ("R", 2)]
        for (k, v) in widths { ws.widths[k] = v }
        ws.showGridLines = false
        func put(_ rng: String, _ val: XValue? = nil, _ font: XFont? = nil, _ fl: String? = nil, _ al: XAlign? = nil,
                 border: Bool = true, fmt: String? = nil) {
            if rng.contains(":") { ws.merges.append(rng) }
            let cs = cells(rng)
            if let val { ws.set(cs[0].0, cs[0].1, val) }
            for (r, c) in cs {
                ws.modify(r, c) { s in
                    if let font { s.font = font }
                    if let fl { s.fill = fl }
                    if let al { s.align = al }
                    if border { s.border = .box(GRID) }
                    if let fmt { s.fmt = fmt }
                }
            }
        }
        let left = XAlign(h: "left", v: "center", indent: 1)
        let center = XAlign(h: "center", v: "center", wrap: true)
        ws.heights[2] = 34
        put("B2:Q2", .text("REKAP SLIK  |  " + (bh ? "BADAN HUKUM" : "INDIVIDU")), XFont(name: F, size: 16, bold: true, color: "FFFFFF"), NAVY,
            XAlign(h: "left", v: "center", indent: 1), border: false)
        ws.heights[3] = 8
        func section(_ rng: String, _ text: String, _ row: Int) {
            ws.heights[row] = 22
            put(rng, .text(text), XFont(name: F, size: 11, bold: true, color: TEAL), nil, XAlign(h: "left", v: "bottom"), border: false)
            for (r, c) in cells(rng) { ws.modify(r, c) { $0.border = .bottom("medium", TEAL) } }
        }
        section("B4:H4", "DATA DEBITUR", 4); section("J4:Q4", "RINGKASAN", 4)
        let labs = bh ? ["Nama", "Nomor Akta", "NPWP", "Tanggal Berdiri"] : ["Nama", "NIK", "NPWP", "Tanggal Lahir"]
        for (i, lab) in labs.enumerated() {
            let r = 5 + i; ws.heights[r] = 22
            put("B\(r):C\(r)", .text(lab), XFont(name: F, size: 11, color: GREY), LIGHT, left)
            put("D\(r):H\(r)", nil, XFont(name: F, size: 11, bold: true), nil, left,
                fmt: (lab == "Tanggal Berdiri" || lab == "Tanggal Lahir") ? "dd mmm yyyy" : "@")
        }
        if !bh {
            ws.heights[9] = 36
            put("B9:C9", .text("Alamat"), XFont(name: F, size: 11, color: GREY), LIGHT, XAlign(h: "left", v: "center", indent: 1))
            put("D9:H9", nil, XFont(name: F, size: 11, bold: true), nil, XAlign(h: "left", v: "center", indent: 1, wrap: true), fmt: "@")
        }
        let tiles = [("J5:L5", "J6:L6", "Jumlah Kreditur", "0"), ("M5:Q5", "M6:Q6", "Total Outstanding", "#,##0"),
                     ("J7:L7", "J8:L8", "Kol Terburuk 12 Bulan", "0"), ("M7:Q7", "M8:Q8", "Flag Restrukturisasi", "@")]
        for (labR, valR, lab, fmt) in tiles {
            put(labR, .text(lab), XFont(name: F, size: 10, color: GREY), LIGHT, XAlign(h: "left", v: "bottom", indent: 1))
            put(valR, nil, XFont(name: F, size: 14, bold: true, color: NAVY), LIGHT, XAlign(h: "left", v: "center", indent: 1), fmt: fmt)
        }
        let hdrFont = XFont(name: F, size: 11, bold: true, color: "FFFFFF")
        let s0 = bh ? (12 + P + 1) : 11
        if bh {
            section("B10:Q10", "PENGURUS", 10)
            ws.heights[11] = 24
            put("B11", .text("No."), hdrFont, NAVY, center); put("C11", .text("Nama"), hdrFont, NAVY, center)
            put("D11:E11", .text("NIK"), hdrFont, NAVY, center); put("F11:Q11", .text("Alamat"), hdrFont, NAVY, center)
            for i in 0..<P {
                let r = 12 + i, z: String? = i % 2 == 1 ? ZEBRA : nil
                put("B\(r)", .int(i + 1), XFont(name: F, size: 11), z, center)
                put("C\(r)", nil, XFont(name: F, size: 11), z, left)
                put("D\(r):E\(r)", nil, XFont(name: F, size: 11), z, left, fmt: "@")
                put("F\(r):Q\(r)", nil, XFont(name: F, size: 11), z, left)
            }
        }
        section("B\(s0):Q\(s0)", "RINCIAN FASILITAS", s0)
        let cols = ["No.", "Nama Bank", "Plafond", "Outstanding", "Pricing", "Kegunaan", "Jenis Fasilitas", "Tanggal Akad Termuda", "Tanggal Jatuh Tempo",
                    "Tenor", "Kol Terburuk", "Kol Terkini", "Flag Restrukturisasi", "Restruktur Ke-", "Jaminan", "Halaman di SLIK"]
        let fmts: [String?] = [nil, "@", "#,##0", "#,##0", "0.00%", "@", "@", "dd mmm yyyy", "dd mmm yyyy", "0 \"Bulan\"", "0", "0", "@", "0", "@", "0"]
        ws.heights[s0 + 1] = 36
        for (j, h) in cols.enumerated() { put("\(XRef.col(2 + j))\(s0 + 1)", .text(h), hdrFont, NAVY, center) }
        for i in 0..<N {
            let r = s0 + 2 + i, z: String? = i % 2 == 1 ? ZEBRA : nil
            for (j, f) in fmts.enumerated() {
                let al = [0, 4, 7, 8, 9, 10, 11, 12, 13, 15].contains(j) ? center
                    : ([2, 3].contains(j) ? XAlign(h: "right", v: "center") : XAlign(h: "left", v: "center", wrap: true))
                put("\(XRef.col(2 + j))\(r)", j == 0 ? .int(i + 1) : nil, XFont(name: F, size: 11), z, al, fmt: f)
            }
        }
        let tr = s0 + 2 + N
        ws.heights[tr] = 22
        put("B\(tr):C\(tr)", .text("Total"), XFont(name: F, size: 11, bold: true), LIGHT, left)
        for col in ["D", "E"] {
            put("\(col)\(tr)", .formula("=SUM(\(col)\(s0 + 2):\(col)\(tr - 1))"), XFont(name: F, size: 11, bold: true), LIGHT,
                XAlign(h: "right", v: "center"), fmt: "#,##0;-#,##0;\"-\"")
        }
        for col in "FGHIJKLMNOPQ" { put("\(col)\(tr)", nil, nil, LIGHT, nil) }
        ws.set(tr + 2, 2, .text((bh ? "Baris Pengurus dan Rincian Fasilitas" : "Baris Rincian Fasilitas") + " bertambah sesuai jumlah data pada iDeb."))
        ws.modify(tr + 2, 2) { $0.font = XFont(name: F, size: 9, italic: true, color: GREY) }
        ws.landscape = true; ws.fitToWidth = 1; ws.fitToHeight = 0; ws.fitToPage = true
        ws.printArea = "A1:R\(tr + 2)"
        return s0
    }

    /// Empty template sheets (5 facility rows, 3 pengurus rows), as in TemplateOutput.xlsx.
    static func templateSheets() -> [XSheet] {
        let ind = XSheet(name: "SLIK Individu"); build(ind, bh: false)
        let bh = XSheet(name: "SLIK BadanHukum"); build(bh, bh: true)
        return [ind, bh]
    }

    static func layout(_ doc: RekapDocument) -> [XSheet] {
        let bh = doc.debtorType == .badanUsaha
        let names = sheetNames(doc)
        var sheets: [XSheet] = []
        for (k, idn) in doc.identities.enumerated() {
            let ws = XSheet(name: names[k])
            sheets.append(ws)
            let act = doc.facilities(of: k)
            let P = max(1, doc.pengurus.count), N = max(1, act.count)
            let s0 = build(ws, bh: bh, N: N, P: P)
            ws.widths["H"] = 38; ws.widths["C"] = 34
            if let longest = act.compactMap(\.jaminan).map(\.count).max(), longest > 0 {
                ws.widths["P"] = min(255, max(ws.widths["P"] ?? 26, Double(longest + 2)))
            }
            func txt(_ s: String) -> XValue { .text(s) }
            func setS(_ ref: String, _ v: XValue?) { let (r, c) = XRef.parse(ref); ws.set(r, c, v) }
            setS("D5", txt(idn.nama?.isEmpty == false ? idn.nama! : doc.debtorName))
            if bh {
                setS("D6", txt(idn.akta)); setS("D7", txt(idn.npwps.first ?? "")); setS("D8", ValueParsers.iDebDate(idn.tanggal).map { .date($0) })
                for (i, p) in doc.pengurus.enumerated() {
                    ws.set(12 + i, 3, txt(p.nama)); ws.set(12 + i, 4, txt(p.nik)); ws.set(12 + i, 6, txt(p.alamat))
                }
            } else {
                setS("D6", txt(idn.nik)); setS("D7", txt(idn.npwps.joined(separator: " / "))); setS("D8", ValueParsers.iDebDate(idn.tanggal).map { .date($0) })
                let al = idn.alamats
                setS("D9", txt(al.count > 1 ? al.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") : (al.first ?? "")))
                let lines = al.reduce(0) { $0 + Int((Double(($1 as NSString).length + 4) / 85).rounded(.up)) }
                ws.heights[9] = Double(max(36, 15 * lines + 8))
            }
            let sum = RulesEngine.summary(act)
            ws.set(6, 10, .int(sum.jumlahKreditur)); setS("M6", .formula("=E\(s0 + 2 + N)"))
            setS("J8", sum.kolTerburuk.map { .int($0) } ?? txt("-"))
            setS("M8", txt(sum.restrukturisasi ? "Ya" : "Tidak"))
            for (i, f) in act.enumerated() {
                let r = s0 + 2 + i
                let vals: [XValue?] = [txt(f.namaBank), f.plafond.map { .decimal($0) }, f.outstanding.map { .decimal($0) }, f.pricing.map { .double($0) },
                                       txt(f.kegunaan), txt(f.jenisFasilitas), f.tanggalAkadTermuda.map { .date($0) }, f.tanggalJatuhTempo.map { .date($0) },
                                       f.tenor.map { .int($0) }, f.kolTerburuk.map { .int($0) }, f.kolTerkini.map { .int($0) }, txt(f.flagRestrukturisasi),
                                       f.restrukturKe.map { .int($0) }, f.jaminan.flatMap { $0.isEmpty ? nil : .text($0) }, .int(f.page)]
                for (j, v) in vals.enumerated() { ws.set(r, 3 + j, v) }
                if f.jaminan?.isEmpty == false {
                    // Jaminan is deliberately a single horizontal, semicolon-separated line.
                    ws.modify(r, 16) { $0.align = XAlign(h: "left", v: "center", wrap: false) }
                }
                // Flag highlight (kept in Excel so the row is easy to check), then the edited fill on top.
                if f.flags.contains(.akadEmpty) && !f.edited.contains(.tanggalAkadTermuda) { ws.modify(r, 9) { $0.fill = flagFill } }
                if f.flags.contains(where: { $0 != .akadEmpty }) { ws.modify(r, 2) { $0.fill = flagFill } }
                for c in f.edited { ws.modify(r, c.excelColumn) { $0.fill = editedFill } }
            }
            if act.isEmpty { ws.set(s0 + 2, 3, txt("Tidak ada fasilitas aktif")) }
            ws.set(s0 + 2 + N + 2, 2, txt(CheckEngine.checkLine(doc)))
            if !bh && idn.alamats.count > 1 { ws.modify(9, 4) { $0.fill = flagFill } }
            for (w, t) in CheckEngine.warningLines(doc, identity: k).enumerated() { ws.set(s0 + 2 + N + 3 + w, 2, txt(t)) }
        }
        // Formula-injection safety: quotePrefix on text cells that look like formulas.
        for ws in sheets {
            for (r, row) in ws.values { for (c, v) in row { if case .text(let t) = v, needsQuotePrefix(t) { ws.modify(r, c) { $0.quotePrefix = true } } } }
        }
        return sheets
    }

    // MARK: package (PoC XlsxWriter.write, returning bytes)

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
    static func num(_ d: Decimal) -> String {
        var v = d
        var r = Decimal()
        NSDecimalRound(&r, &v, 0, .plain)
        if r == d { return NSDecimalNumber(decimal: r).stringValue }
        return NSDecimalNumber(decimal: d).description(withLocale: Locale(identifier: "en_US_POSIX"))
    }
    static let excelEpoch: Date = ValueParsers.utc.date(from: DateComponents(year: 1899, month: 12, day: 30))!

    /// Cell value as written in the sheet XML (also the read-back expectation).
    static func rendered(_ v: XValue) -> String {
        switch v {
        case .text(let t): return esc(t).replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"")
        case .int(let i): return String(i)
        case .decimal(let d): return num(d)
        case .double(let d): return num(d)
        case .date(let d): return num(d.timeIntervalSince(excelEpoch) / 86400)
        case .formula(let f): return String(f.dropFirst())
        }
    }

    static func package(_ sheets: [XSheet]) -> Data {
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
                    case .formula(let f): x += "<c r=\"\(ref)\"\(sa)><f>\(esc(String(f.dropFirst())))</f><v></v></c>"
                    case let v?: x += "<c r=\"\(ref)\"\(sa) t=\"n\"><v>\(rendered(v))</v></c>"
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
            st += f.color.map { "<color rgb=\"00\($0)\"/>" } ?? (f == XFont() ? "<color theme=\"1\"/>" : "")
            st += "<sz val=\"\(num(f.size))\"/><name val=\"\(esc(f.name))\"/><family val=\"2\"/>"
            st += f.name == "Calibri" ? "<scheme val=\"minor\"/>" : ""
            st += "</font>"
        }
        st += "</fonts><fills count=\"\(fills.count)\"><fill><patternFill/></fill><fill><patternFill patternType=\"gray125\"/></fill>"
        for f in fills.dropFirst(2) { st += "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"00\(f ?? "FFFFFF")\"/><bgColor indexed=\"64\"/></patternFill></fill>" }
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
            let fontId = s.font.flatMap { fonts.firstIndex(of: $0) } ?? 0
            let fillId = s.fill.flatMap { f in fills.firstIndex { $0 == f } } ?? 0
            let borderId = borders.firstIndex(of: s.border) ?? 0
            let fmtId = s.fmt.flatMap { builtin[$0] ?? numFmts[$0] } ?? 0
            st += "<xf numFmtId=\"\(fmtId)\" fontId=\"\(fontId)\" fillId=\"\(fillId)\" borderId=\"\(borderId)\" xfId=\"0\""
            if fmtId != 0 { st += " applyNumberFormat=\"1\"" }
            if fontId != 0 { st += " applyFont=\"1\"" }
            if fillId != 0 { st += " applyFill=\"1\"" }
            if borderId != 0 { st += " applyBorder=\"1\"" }
            if s.quotePrefix { st += " quotePrefix=\"1\"" }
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
        return zip.finish()
    }

    // MARK: read-back

    /// Reads the workbook bytes back and compares every written cell (and the sheet names) with the
    /// sheets that were meant to be written. Throws EngineError.writeVerificationFailed on any difference.
    static func verify(_ data: Data, sheets: [XSheet]) throws {
        let book: XlsxReader.Workbook
        do { book = try XlsxReader.read(data) } catch { throw EngineError.writeVerificationFailed("unreadable") }
        guard book.sheetNames == sheets.map(\.name) else { throw EngineError.writeVerificationFailed("sheets") }
        for (i, sh) in sheets.enumerated() {
            let got = book.cells[i]
            var expected: [String: String] = [:]
            for (r, row) in sh.values { for (c, v) in row { expected[XRef.ref(r, c)] = rendered(v) } }
            guard got.count == expected.count else { throw EngineError.writeVerificationFailed("\(sh.name): count") }
            for (ref, v) in expected where got[ref] != v { throw EngineError.writeVerificationFailed("\(sh.name)!\(ref)") }
        }
    }
}

/// Minimal xlsx reader: sheet names and cell values (shared strings resolved, formulas as their text).
/// Used by the read-back check and by the tests.
public enum XlsxReader {
    public struct Workbook: Sendable {
        public var sheetNames: [String]
        /// Per sheet: cell reference -> value text (number text, string, or formula without "=").
        public var cells: [[String: String]]
        /// Per sheet: cell reference -> fill colour (RRGGBB) where a solid fill is set.
        public var fills: [[String: String]]
    }

    public static func read(_ data: Data) throws -> Workbook {
        let parts = try ZipReader.entries(data)
        guard let wbx = parts["xl/workbook.xml"], let relx = parts["xl/_rels/workbook.xml.rels"] else { throw ZipReader.ZipError.malformed }
        let strings = parts["xl/sharedStrings.xml"].map { SharedStrings.parse($0) } ?? []
        let fillsByXf = parts["xl/styles.xml"].map { StyleFills.parse($0) } ?? []
        let rels = Rels.parse(relx)
        let sheets = WorkbookSheets.parse(wbx)
        var names: [String] = [], cells: [[String: String]] = [], fills: [[String: String]] = []
        for (name, rid) in sheets {
            guard var target = rels[rid] else { throw ZipReader.ZipError.malformed }
            if target.hasPrefix("/") { target.removeFirst() } else if !target.hasPrefix("xl/") { target = "xl/" + target }
            guard let x = parts[target] else { throw ZipReader.ZipError.malformed }
            let s = SheetCells.parse(x, strings: strings, fills: fillsByXf)
            names.append(name); cells.append(s.values); fills.append(s.fills)
        }
        return Workbook(sheetNames: names, cells: cells, fills: fills)
    }

    private final class SharedStrings: NSObject, XMLParserDelegate {
        var out: [String] = [], cur = "", inT = false, inSI = false
        static func parse(_ d: Data) -> [String] { let p = XMLParser(data: d); let s = SharedStrings(); p.delegate = s; p.parse(); return s.out }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            if e == "si" { inSI = true; cur = "" } else if e == "t" && inSI { inT = true }
        }
        func parser(_ p: XMLParser, foundCharacters s: String) { if inT { cur += s } }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            if e == "t" { inT = false } else if e == "si" { out.append(cur); inSI = false }
        }
    }

    private final class StyleFills: NSObject, XMLParserDelegate {
        var fills: [String?] = [], xfs: [String?] = [], inFills = false, inXfs = false, curFill: String? = nil
        static func parse(_ d: Data) -> [String?] { let p = XMLParser(data: d); let s = StyleFills(); p.delegate = s; p.parse(); return s.xfs }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            switch e {
            case "fills": inFills = true
            case "fill" where inFills: curFill = nil
            case "fgColor" where inFills: curFill = a["rgb"].map { String($0.suffix(6)) }
            case "cellXfs": inXfs = true
            case "xf" where inXfs: xfs.append(Int(a["fillId"] ?? "0").flatMap { fills.indices.contains($0) ? fills[$0] : nil })
            default: break
            }
        }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            if e == "fill" && inFills { fills.append(curFill) } else if e == "fills" { inFills = false } else if e == "cellXfs" { inXfs = false }
        }
    }

    private final class Rels: NSObject, XMLParserDelegate {
        var out: [String: String] = [:]
        static func parse(_ d: Data) -> [String: String] { let p = XMLParser(data: d); let s = Rels(); p.delegate = s; p.parse(); return s.out }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            if e == "Relationship", let id = a["Id"], let t = a["Target"] { out[id] = t }
        }
    }

    private final class WorkbookSheets: NSObject, XMLParserDelegate {
        var out: [(String, String)] = []
        static func parse(_ d: Data) -> [(String, String)] { let p = XMLParser(data: d); let s = WorkbookSheets(); p.delegate = s; p.parse(); return s.out }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            if e == "sheet", let n = a["name"], let id = a["r:id"] { out.append((n, id)) }
        }
    }

    private final class SheetCells: NSObject, XMLParserDelegate {
        let strings: [String], xfFills: [String?]
        var values: [String: String] = [:], fills: [String: String] = [:]
        var ref = "", type = "", text = "", formula = "", inV = false, inF = false, inIS = false
        init(strings: [String], fills: [String?]) { self.strings = strings; self.xfFills = fills }
        static func parse(_ d: Data, strings: [String], fills: [String?]) -> SheetCells {
            let s = SheetCells(strings: strings, fills: fills); let p = XMLParser(data: d); p.delegate = s; p.parse(); return s
        }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            switch e {
            case "c":
                ref = a["r"] ?? ""; type = a["t"] ?? "n"; text = ""; formula = ""
                if let s = a["s"].flatMap(Int.init), xfFills.indices.contains(s), let f = xfFills[s] { fills[ref] = f }
            case "v": inV = true
            case "f": inF = true
            case "is": inIS = true
            default: break
            }
        }
        func parser(_ p: XMLParser, foundCharacters s: String) { if inV || inIS { text += s } else if inF { formula += s } }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            switch e {
            case "v": inV = false
            case "f": inF = false
            case "is": inIS = false
            case "c":
                if !formula.isEmpty { values[ref] = formula }
                else if type == "s", let i = Int(text), strings.indices.contains(i) { values[ref] = strings[i] }
                else if !text.isEmpty { values[ref] = text }
            default: break
            }
        }
    }
}
