// Port of builder.py build() (layout) and fill.py write() (filling the sheets).
import Foundation

enum Builder {
    static let F = "Aptos Narrow"
    static let NAVY = "1F3864", TEAL = "2E75B6", LIGHT = "EAF1FB", GRID = "D0D7E2", ZEBRA = "F7F9FC", GREY = "595959"

    static func cells(_ rng: String) -> [(Int, Int)] {
        let p = rng.split(separator: ":").map { XRef.parse(String($0)) }
        let (r0, c0) = p[0], (r1, c1) = p.count > 1 ? p[1] : p[0]
        return (r0...r1).flatMap { r in (c0...c1).map { (r, $0) } }
    }

    /// builder.build(ws, kind, N, P) → s0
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

    /// fill.write(d, path) → (active facilities, ringkasan, identities, pengurus)
    @discardableResult
    static func write(_ d: Debtor, to url: URL) throws -> (Int, Int?, Int, Int) {
        let bh = d.business
        var ids = Fill.groupIds(d)
        if ids.isEmpty { ids = [Ident()] }
        func owner(_ f: Facility) -> Int {
            // match the facility's lender to the identity blocks it reported; the PDF can cut long names, so a prefix match counts
            let b = Fill.norm(f.bank)
            var hit = Set<Int>()
            for (k, g) in ids.enumerated() { for p in g.pelapors where p == b || p.hasPrefix(b) || b.hasPrefix(p) { hit.insert(k) } }
            return hit.count == 1 ? hit.first! : 0
        }
        let owners = d.active.map(owner)
        var sheets: [XSheet] = []
        for (k, idn) in ids.enumerated() {
            let ws = XSheet(name: (bh ? "SLIK BadanHukum" : "SLIK Individu") + (k == 0 ? "" : " (\(k + 1))"))
            sheets.append(ws)
            let act = zip(d.active, owners).filter { $0.1 == k }.map { $0.0 }
            let P = max(1, d.pengurus.count), N = max(1, act.count)
            let s0 = build(ws, bh: bh, N: N, P: P)
            ws.widths["H"] = 38; ws.widths["C"] = 34
            func txt(_ s: String) -> XValue { .text(s) }
            func setS(_ ref: String, _ v: XValue?) { let (r, c) = XRef.parse(ref); ws.set(r, c, v) }
            setS("D5", txt((idn.nama?.isEmpty == false ? idn.nama! : d.nama)))
            if bh {
                setS("D6", txt(idn.akta)); setS("D7", txt(idn.npwp)); setS("D8", Fill.todate(idn.tgl).map { .date($0) })
                for (i, p) in d.pengurus.enumerated() {
                    ws.set(12 + i, 3, txt(p.nama)); ws.set(12 + i, 4, txt(p.nik)); ws.set(12 + i, 6, txt(p.alamat))
                }
            } else {
                setS("D6", txt(idn.nik)); setS("D7", txt(idn.npwps.joined(separator: " / "))); setS("D8", Fill.todate(idn.tgl).map { .date($0) })
                let al = idn.alamats
                setS("D9", txt(al.count > 1 ? al.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") : (al.first ?? "")))
                let lines = al.reduce(0) { $0 + Int((Double(($1 as NSString).length + 4) / 85).rounded(.up)) }
                ws.heights[9] = Double(max(36, 15 * lines + 8))
            }
            ws.set(6, 10, .int(Set(act.map(\.bank)).count)); setS("M6", .formula("=E\(s0 + 2 + N)"))
            let kw = act.compactMap(\.kolw).filter { $0 != 0 }.max()
            setS("J8", kw.map { .int($0) } ?? txt("-"))
            setS("M8", txt(act.contains { $0.restr == "Ya" } ? "Ya" : "Tidak"))
            for (i, f) in act.enumerated() {
                let r = s0 + 2 + i
                let vals: [XValue?] = [txt(f.bank), f.plafon.map { .int($0) }, f.out.map { .int($0) }, f.pricing.map { .double($0) },
                                       txt(f.guna), txt(f.jenis), f.akad.map { .date($0) }, f.jt.map { .date($0) }, f.tenor.map { .int($0) },
                                       f.kolw.map { .int($0) }, f.koln.map { .int($0) }, txt(f.restr), .int(f.rke), nil, .int(f.page)]
                for (j, v) in vals.enumerated() { ws.set(r, 3 + j, v) }
                if f.review { ws.modify(r, 9) { $0.fill = "FFF6DB" } }
            }
            if act.isEmpty { ws.set(s0 + 2, 3, txt("Tidak ada fasilitas aktif")) }
            let grand = d.active.reduce(0) { $0 + ($1.out ?? 0) }
            let chk = d.ringkasan == nil ? "-" : (grand == d.ringkasan! ? "Cocok" : "Selisih")
            ws.set(s0 + 2 + N + 2, 2, txt("Cek Total Outstanding vs Baki Debet Ringkasan Fasilitas: \(chk)"))
            var warn: [String] = []
            if ids.count > 1 { warn.append("iDeb ini memuat \(ids.count) identitas berbeda (nama/NIK/NPWP/tanggal lahir). Sheet ini identitas ke-\(k + 1); pastikan apakah orang yang sama.") }
            if idn.alamats.count > 1 {
                ws.modify(9, 4) { $0.fill = "FFF6DB" }
                warn.append("Pelapor melaporkan \(idn.alamats.count) alamat berbeda untuk identitas ini. Mohon cek manual.")
            }
            for (w, t) in warn.enumerated() { ws.set(s0 + 2 + N + 3 + w, 2, txt("Perhatian: " + t)) }
        }
        try XlsxWriter.write(sheets, to: url)
        return (d.active.count, d.ringkasan, ids.count, d.pengurus.count)
    }
}
