import Foundation

/// Port of prototype-python/fill.py `group_ids` and `write`.

struct IdGroup {
    var first: Identity
    var pelapor: Set<String> = []
    var npwps: [String] = []
    var alamats: [String] = []
}

enum Writer {
    static func nname(_ x: String) -> String { x.uppercased().sub(#"[^A-Z0-9]"#, "") }
    static func naddr(_ x: String) -> String {
        let up = x.uppercased() as NSString
        let toks = Rx(#"[A-Z]+|\d+"#).all(up).map { m -> String in
            let t = m.g(0)!
            return t.allSatisfy(\.isNumber) ? String(Int(t) ?? 0) : t
        }
        return toks.sorted().joined(separator: " ")
    }
    static func norm(_ x: String) -> String { x.sub(#"\s+"#, " ").strip.lowercased() }

    /// FR-RUL-3: one group per distinct identity. Individual: same name, NIK and DOB, and NPWP equal or
    /// not reported. Business: same NPWP. Each group keeps the lenders (Pelapor) that reported it.
    static func groupIds(_ d: Debtor) -> [IdGroup] {
        var groups: [IdGroup] = []
        for i in d.ids {
            let same: (IdGroup) -> Bool
            if d.business {
                same = { $0.first.npwp == i.npwp }
            } else {
                same = { g in g.first.nik == i.nik && g.first.tgl == i.tgl && nname(g.first.nama) == nname(i.nama)
                    && (g.npwps.isEmpty || i.npwp.isEmpty || g.npwps.contains(i.npwp)) }
            }
            var k = groups.firstIndex(where: same)
            if k == nil { groups.append(IdGroup(first: i)); k = groups.count - 1 }
            var g = groups[k!]
            if !i.alamat.isEmpty && !g.alamats.map(naddr).contains(naddr(i.alamat)) { g.alamats.append(i.alamat) }
            if !i.npwp.isEmpty && !g.npwps.contains(i.npwp) { g.npwps.append(i.npwp) }
            if !i.pelapor.isEmpty { g.pelapor.insert(norm(i.pelapor)) }
            groups[k!] = g
        }
        return groups
    }

    struct Result { var active: Int; var ringkasan: Int?; var sheets: Int; var pengurus: Int; var check: String }

    static func workbook(_ d: Debtor) -> (XWorkbook, Result) {
        let wb = XWorkbook()
        let kind = d.business ? "bh" : "ind"
        var ids = groupIds(d)
        let business = d.business
        if ids.isEmpty { ids = [IdGroup(first: Identity())] }
        func owner(_ f: Facility) -> Int {
            // match the facility's lender to the identity blocks it reported; the PDF can cut long names, so a prefix match counts
            let b = norm(f.bank)
            var hit = Set<Int>()
            for (k, g) in ids.enumerated() { for p in g.pelapor where p == b || p.hasPrefix(b) || b.hasPrefix(p) { hit.insert(k) } }
            return hit.count == 1 ? hit.first! : 0
        }
        var check = ""
        for (k, idn) in ids.enumerated() {
            let title = (kind == "bh" ? "SLIK BadanHukum" : "SLIK Individu") + (k == 0 ? "" : " (\(k + 1))")
            let ws = XSheet(title: title)
            wb.sheets.append(ws)
            let act = d.active.filter { owner($0) == k }
            let P = max(1, d.pengurus.count), N = max(1, act.count)
            let s0 = Builder.build(ws, kind: kind, N: N, P: P)
            ws.colWidths["H"] = 38; ws.colWidths["C"] = 34
            // Business groups carry no name (Python: idn.get('nama') or d['nama']).
            let nm = business ? "" : idn.first.nama
            ws.set("D5", .text(nm.isEmpty ? d.nama : nm))
            if kind == "bh" {
                ws.set("D6", .text(idn.first.akta)); ws.set("D7", .text(idn.first.npwp))
                ws.set("D8", Parser.todate(idn.first.tgl).map { .date($0) })
                for (i, p) in d.pengurus.enumerated() {
                    ws.set(12 + i, 3, .text(p.nama)); ws.set(12 + i, 4, .text(p.nik)); ws.set(12 + i, 6, .text(p.alamat))
                }
            } else {
                ws.set("D6", .text(idn.first.nik)); ws.set("D7", .text(idn.npwps.joined(separator: " / ")))
                ws.set("D8", Parser.todate(idn.first.tgl).map { .date($0) })
                let al = idn.alamats
                ws.set("D9", .text(al.count > 1 ? al.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") : (al.first ?? "")))
                let lines = al.reduce(0) { $0 + ((($1 as NSString).length + 4) + 84) / 85 }
                ws.rowHeights[9] = Double(max(36, 15 * lines + 8))
            }
            ws.set("J6", .int(Set(act.map(\.bank)).count)); ws.set("M6", .formula("E\(s0 + 2 + N)"))
            let worst = act.compactMap { $0.kolw }.filter { $0 != 0 }.max()
            ws.set("J8", worst.map { .int($0) } ?? .text("-"))
            ws.set("M8", .text(act.contains { $0.restr == "Ya" } ? "Ya" : "Tidak"))
            for (i, f) in act.enumerated() {
                let r = s0 + 2 + i
                let vals: [XValue?] = [.text(f.bank), f.plafon.map { .int($0) }, f.out.map { .int($0) }, f.pricing.map { .num($0) },
                                       .text(f.guna), .text(f.jenis), f.akad.map { .date($0) }, f.jt.map { .date($0) },
                                       f.tenor.map { .int($0) }, f.kolw.map { .int($0) }, f.koln.map { .int($0) }, .text(f.restr),
                                       .int(f.rke), nil, .int(f.page)]
                for (j, v) in vals.enumerated() where v != nil { ws.set(r, 3 + j, v) }   // openpyxl ws.cell ignores None
                if f.review { var c = ws[r, 9]; c.style.fill = "FFF6DB"; ws[r, 9] = c }
            }
            if act.isEmpty { ws.set(s0 + 2, 3, .text("Tidak ada fasilitas aktif")) }
            let grand = d.active.reduce(0) { $0 + ($1.out ?? 0) }
            let chk = d.ringkasan == nil ? "-" : (grand == d.ringkasan! ? "Cocok" : "Selisih")
            check = chk
            ws.set(s0 + 2 + N + 2, 2, .text("Cek Total Outstanding vs Baki Debet Ringkasan Fasilitas: \(chk)"))
            var warn: [String] = []
            if ids.count > 1 {
                warn.append("iDeb ini memuat \(ids.count) identitas berbeda (nama/NIK/NPWP/tanggal lahir). Sheet ini identitas ke-\(k + 1); pastikan apakah orang yang sama.")
            }
            if idn.alamats.count > 1 {
                var c = ws["D9"]; c.style.fill = "FFF6DB"; ws["D9"] = c
                warn.append("Pelapor melaporkan \(idn.alamats.count) alamat berbeda untuk identitas ini. Mohon cek manual.")
            }
            for (w, txt) in warn.enumerated() { ws.set(s0 + 2 + N + 3 + w, 2, .text("Perhatian: " + txt)) }
        }
        return (wb, Result(active: d.active.count, ringkasan: d.ringkasan, sheets: ids.count, pengurus: d.pengurus.count, check: check))
    }

    static func safeName(_ d: Debtor, fallback: String) -> String {
        var s = (d.nama.isEmpty ? fallback : d.nama).sub(#"[^A-Za-z0-9]+"#, "_")
        while s.hasPrefix("_") { s.removeFirst() }
        while s.hasSuffix("_") { s.removeLast() }
        return s
    }
}
