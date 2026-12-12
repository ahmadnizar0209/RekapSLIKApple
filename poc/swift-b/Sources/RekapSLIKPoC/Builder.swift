import Foundation

/// Port of prototype-python/builder.py `build`: the empty sheet layout (title, Data Debitur,
/// summary tiles, Pengurus for business debtors, Rincian Fasilitas with total row).
enum Builder {
    static let F = "Aptos Narrow"
    static let NAVY = "1F3864", TEAL = "2E75B6", LIGHT = "EAF1FB", GRID = "D0D7E2", ZEBRA = "F7F9FC", GREY = "595959"

    static func font(_ size: Double = 11, bold: Bool = false, italic: Bool = false, color: String? = nil) -> XFont {
        XFont(name: F, size: size, bold: bold, italic: italic, color: color)
    }

    /// Returns s0, the row of the RINCIAN FASILITAS section header.
    @discardableResult
    static func build(_ ws: XSheet, kind: String, N: Int = 5, P: Int = 3) -> Int {
        let thin = XSide(style: "thin", color: GRID)
        let box = XBorder(left: thin, right: thin, top: thin, bottom: thin)
        let widths: [(String, Double)] = [("A", 2), ("B", 6), ("C", 30), ("D", 16), ("E", 18), ("F", 10), ("G", 16), ("H", 18), ("I", 16),
                                          ("J", 16), ("K", 11), ("L", 12), ("M", 12), ("N", 17), ("O", 12), ("P", 26), ("Q", 12), ("R", 2)]
        for (k, v) in widths { ws.colWidths[k] = v }
        ws.showGridLines = false

        func put(_ rng: String, _ val: XValue? = nil, _ font: XFont? = nil, _ fl: String? = nil, _ al: XAlign? = nil,
                 border: Bool = true, fmt: String? = nil) {
            if rng.contains(":") { ws.merges.append(rng) }
            let first = rng.split(separator: ":")[0]
            if let val { ws.set(String(first), val) }
            for (r, c) in XSheet.cellsIn(rng) {
                var x = ws[r, c]
                if let font { x.style.font = font }
                if let fl { x.style.fill = fl }
                if let al { x.style.align = al }
                if border { x.style.border = box }
                if let fmt { x.style.numFmt = fmt }
                ws[r, c] = x
            }
        }
        let left = XAlign(h: "left", v: "center", indent: 1)
        let center = XAlign(h: "center", v: "center", wrap: true)

        // Title
        ws.rowHeights[2] = 34
        put("B2:Q2", .text("REKAP SLIK  |  " + (kind == "bh" ? "BADAN HUKUM" : "INDIVIDU")), font(16, bold: true, color: "FFFFFF"), NAVY,
            XAlign(h: "left", v: "center", indent: 1), border: false)
        ws.rowHeights[3] = 8

        func section(_ rng: String, _ text: String, _ row: Int) {
            ws.rowHeights[row] = 22
            put(rng, .text(text), font(11, bold: true, color: TEAL), nil, XAlign(h: "left", v: "bottom"), border: false)
            for (r, c) in XSheet.cellsIn(rng) {
                var x = ws[r, c]; x.style.border = XBorder(bottom: XSide(style: "medium", color: TEAL)); ws[r, c] = x
            }
        }
        section("B4:H4", "DATA DEBITUR", 4); section("J4:Q4", "RINGKASAN", 4)

        // Data debitur
        let labels = kind == "bh" ? ["Nama", "Nomor Akta", "NPWP", "Tanggal Berdiri"] : ["Nama", "NIK", "NPWP", "Tanggal Lahir"]
        for (i, lab) in labels.enumerated() {
            let r = 5 + i; ws.rowHeights[r] = 22
            put("B\(r):C\(r)", .text(lab), font(11, color: GREY), LIGHT, left)
            put("D\(r):H\(r)", nil, font(11, bold: true), nil, left, fmt: (lab == "Tanggal Berdiri" || lab == "Tanggal Lahir") ? "dd mmm yyyy" : "@")
        }
        if kind == "ind" {
            ws.rowHeights[9] = 36
            put("B9:C9", .text("Alamat"), font(11, color: GREY), LIGHT, XAlign(h: "left", v: "center", indent: 1))
            put("D9:H9", nil, font(11, bold: true), nil, XAlign(h: "left", v: "center", indent: 1, wrap: true), fmt: "@")
        }
        // KPI tiles 2x2
        let tiles = [("J5:L5", "J6:L6", "Jumlah Kreditur", "0"), ("M5:Q5", "M6:Q6", "Total Outstanding", "#,##0"),
                     ("J7:L7", "J8:L8", "Kol Terburuk 12 Bulan", "0"), ("M7:Q7", "M8:Q8", "Flag Restrukturisasi", "@")]
        for (labR, valR, lab, f) in tiles {
            put(labR, .text(lab), font(10, color: GREY), LIGHT, XAlign(h: "left", v: "bottom", indent: 1))
            put(valR, nil, font(14, bold: true, color: NAVY), LIGHT, XAlign(h: "left", v: "center", indent: 1), fmt: f)
        }
        let hdrFont = font(11, bold: true, color: "FFFFFF")
        let s0 = kind == "bh" ? (12 + P + 1) : 11
        if kind == "bh" {
            section("B10:Q10", "PENGURUS", 10)
            ws.rowHeights[11] = 24
            put("B11", .text("No."), hdrFont, NAVY, center); put("C11", .text("Nama"), hdrFont, NAVY, center)
            put("D11:E11", .text("NIK"), hdrFont, NAVY, center); put("F11:Q11", .text("Alamat"), hdrFont, NAVY, center)
            for i in 0..<P {
                let r = 12 + i, z: String? = i % 2 == 1 ? ZEBRA : nil
                put("B\(r)", .int(i + 1), font(), z, center)
                put("C\(r)", nil, font(), z, left)
                put("D\(r):E\(r)", nil, font(), z, left, fmt: "@")
                put("F\(r):Q\(r)", nil, font(), z, left)
            }
        }
        // Facilities
        section("B\(s0):Q\(s0)", "RINCIAN FASILITAS", s0)
        let cols = ["No.", "Nama Bank", "Plafond", "Outstanding", "Pricing", "Kegunaan", "Jenis Fasilitas", "Tanggal Akad Termuda",
                    "Tanggal Jatuh Tempo", "Tenor", "Kol Terburuk", "Kol Terkini", "Flag Restrukturisasi", "Restruktur Ke-", "Jaminan", "Halaman di SLIK"]
        let fmts: [String?] = [nil, "@", "#,##0", "#,##0", "0.00%", "@", "@", "dd mmm yyyy", "dd mmm yyyy", "0 \"Bulan\"", "0", "0", "@", "0", "@", "0"]
        ws.rowHeights[s0 + 1] = 36
        for (j, h) in cols.enumerated() { put("\(XSheet.col(2 + j))\(s0 + 1)", .text(h), hdrFont, NAVY, center) }
        let centerCols: Set<Int> = [0, 4, 7, 8, 9, 10, 11, 12, 13, 15]
        for i in 0..<N {
            let r = s0 + 2 + i, z: String? = i % 2 == 1 ? ZEBRA : nil
            for (j, f) in fmts.enumerated() {
                let al = centerCols.contains(j) ? center : ((j == 2 || j == 3) ? XAlign(h: "right", v: "center") : XAlign(h: "left", v: "center", wrap: true))
                put("\(XSheet.col(2 + j))\(r)", j == 0 ? .int(i + 1) : nil, font(), z, al, fmt: f)
            }
        }
        let tr = s0 + 2 + N
        ws.rowHeights[tr] = 22
        put("B\(tr):C\(tr)", .text("Total"), font(bold: true), LIGHT, left)
        for col in ["D", "E"] {
            put("\(col)\(tr)", .formula("SUM(\(col)\(s0 + 2):\(col)\(tr - 1))"), font(bold: true), LIGHT, XAlign(h: "right", v: "center"), fmt: "#,##0;-#,##0;\"-\"")
        }
        for col in "FGHIJKLMNOPQ" { put("\(col)\(tr)", nil, nil, LIGHT, nil) }
        ws.set(tr + 2, 2, .text((kind == "bh" ? "Baris Pengurus dan Rincian Fasilitas" : "Baris Rincian Fasilitas") + " bertambah sesuai jumlah data pada iDeb."))
        var foot = ws[tr + 2, 2]; foot.style.font = font(9, italic: true, color: GREY); ws[tr + 2, 2] = foot
        ws.landscapeFitToWidth = true
        ws.printArea = "A1:R\(tr + 2)"
        return s0
    }
}
