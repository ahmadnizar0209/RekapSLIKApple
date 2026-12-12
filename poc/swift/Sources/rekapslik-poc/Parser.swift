// Port of fill.py parse() and helpers. Function and field names follow the Python prototype.
import Foundation

struct Ident {
    var nama: String?            // individual only
    var nik = "", npwp = "", tgl = "", akta = "", pelapor = "", alamat = ""
    // grouping (group_ids)
    var pelapors: Set<String> = []
    var npwps: [String] = []
    var alamats: [String] = []
}

struct Pengurus { var nama: String, nik: String, alamat: String, upd: Date }

struct Facility {
    var page: Int
    var bank: String
    var out: Int?
    var kondisi: String
    var plafon: Int?
    var pricing: Double?
    var guna: String
    var jenis: String
    var akad: Date?
    var jt: Date?
    var tenor: Int?
    var kolw: Int?
    var koln: Int?
    var restr: String
    var rke: Int
    var review: Bool
}

struct Debtor {
    var nama: String
    var business: Bool
    var ids: [Ident] = []
    var pengurus: [Pengurus] = []
    var active: [Facility] = []
    var ringkasan: Int?
}

enum Fill {
    static let MON = ["Januari": 1, "Februari": 2, "Maret": 3, "April": 4, "Mei": 5, "Juni": 6, "Juli": 7,
                      "Agustus": 8, "September": 9, "Oktober": 10, "November": 11, "Desember": 12]
    static let DATE = #"(\d{2}) ([A-Z][a-z]+) (\d{4})"#
    static let rxDate = Rx(DATE)
    static var utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()

    static func todate(_ d: String?) -> Date? {
        guard let m = rxDate.fullmatch(d ?? ""), let mon = MON[m.gs(2)] else { return nil }
        return utc.date(from: DateComponents(year: Int(m.gs(3)), month: mon, day: Int(m.gs(1))))
    }

    private static var fieldCache: [String: Rx] = [:]
    static func field(_ block: NSString, _ label: String, date: Bool = false) -> String {
        let rx: Rx
        if let c = fieldCache[label] { rx = c } else {
            rx = Rx(#"(?<!\S)"# + NSRegularExpression.escapedPattern(for: label) + #"[ \t]{2,}(\S(?:.*?\S)?)(?=[ \t]{2,}|$)"#, multiline: true)
            fieldCache[label] = rx
        }
        var v = rx.search(block)?.gs(1).py_strip ?? ""
        if date && rxDate.fullmatch(v) == nil { v = "" }
        return v
    }

    static func money(_ s: String) -> Int? {
        let t = s.replacingOccurrences(of: "Rp", with: "").py_strip
        if t.isEmpty { return nil }
        let head = t.split(separator: ",", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return Int(head.replacingOccurrences(of: ".", with: ""))
    }

    static let rxAlamatHdr = Rx(#"^(Alamat\s+Kelurahan.*)$"#, multiline: true)
    /// Alamat block after an identity line: street (may wrap) + Kelurahan, Kecamatan, Kab/Kota, Kode Pos.
    static func address(_ t: NSString, _ pos: Int) -> String {
        guard let h = rxAlamatHdr.search(t, from: pos), h.start - pos <= 400 else { return "" }
        let hdr = h.gs(1)
        let cut = ["Kelurahan", "Kecamatan", "Kabupaten", "Kode Pos", "Negara"].map { hdr.py_find($0) }
        var lines: [String] = []
        // t[h.end():].split('\n')[1:], read lazily
        var p = h.end
        var skippedFirst = false
        while p <= t.length {
            let nl = t.range(of: "\n", options: [], range: NSRange(location: p, length: t.length - p))
            let lineEnd = nl.location == NSNotFound ? t.length : nl.location
            let ln = t.substring(with: NSRange(location: p, length: lineEnd - p))
            if skippedFirst {
                if ln.hasPrefix("Pekerjaan") || lines.count > 6 { break }
                if !ln.py_strip.isEmpty { lines.append(ln) }
            }
            skippedFirst = true
            if nl.location == NSNotFound { break }
            p = lineEnd + 1
        }
        guard let first = lines.first else { return "" }
        func seg(_ a: Int, _ b: Int) -> String { a > 0 ? first.py_slice(a, b).py_strip : "" }
        let street = ([first.py_slice(nil, cut[0]).py_strip] + lines.dropFirst().map { $0.py_strip }).joined(separator: " ")
        let parts = [street, seg(cut[0], cut[1]), seg(cut[1], cut[2]), seg(cut[2], cut[3]), seg(cut[3], cut[4])]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static let rxNama = Rx(#"^Nama\s.*\n(.+?)(?:\s{2,}|$)"#, multiline: true)
    static let rxBU = Rx(#"^(Nama Debitur\s+NPWP.*)\n\s*\n(.+)\n(.+)"#, multiline: true)
    static let rxNPWP = Rx(#"\s(\d{15,16})\s"#)
    static let rxAkta = Rx(#"(\S+)\s*/"#)
    static let rxPeng = Rx(#"(\d+ - .+?) / (\d{2} [A-Z][a-z]+ \d{4})|^\s+Pemilik\s*\n(\S.+?)\s{2,}(\d{6,16})\s{2,}.*\n(?:\s*\n)?Alamat.*\n(?:\s*\n)?(\S.+?)(?:\s{2,}|$)"#, multiline: true)
    static let rxInd = Rx(#"^(.*NIK /.*)\n\s+(\d{16})(?:\s+(\d{15,16}))?\s+(\d{2} [A-Z][a-z]+ \d{4})"#, multiline: true)
    static let rxSpaces2 = Rx(#"\s{2,}"#)
    static let rxSlashEnd = Rx(#"\s*/\s*$"#)
    static let rxKredit = Rx(#"^Kredit/Pembiayaan\s*\n"#, multiline: true)
    static let rxHdr = Rx(#"Pelapor.*\n\s*\n?\s*(\d+ - .+?)\s{2,}(.+?)\s{2,}(Rp [\d.,]+)\s{2,}(.+)"#)
    static let rxRows = Rx(#"^(?:Tunggakan)?\s+((?:\d+\s+\d+\s+){2,}\d+\s+\d+)\s*$"#, multiline: true)
    static let rxBankCode = Rx(#"^\d+ - "#)
    static let rxBaki = Rx(#"^Baki Debet\s+(.+)$"#, multiline: true)

    static func parse(_ text: String) -> Debtor {
        let t = text as NSString
        let pages = text.components(separatedBy: "\u{0C}")
        let head = text.py_slice(nil, 6000)
        let business = head.contains("Nama Debitur") && head.contains("Bentuk BU")
        let nm = rxNama.search(t)
        var d = Debtor(nama: nm?.gs(1).py_strip ?? "", business: business)
        if business {
            for m in rxBU.finditer(t) {
                let h = m.gs(1), l1 = m.gs(2)
                var l2 = m.gs(3)
                let c0 = h.py_find("No/Tgl Akta"), c1 = h.py_find("Pelapor")
                let npwp = rxNPWP.search(l1)
                let akta = c0 > 0 ? rxAkta.search(l1.py_slice(c0 - 2, c1 - 1)) : nil
                l2 = c0 > 0 ? l2.py_slice(c0 - 2, c1 + 2) : l2
                let dt = rxDate.search(l2)
                var id = Ident()
                id.npwp = npwp?.gs(1) ?? ""; id.akta = akta?.gs(1) ?? ""; id.tgl = dt?.whole ?? ""
                d.ids.append(id)
            }
            var peng: [String: Pengurus] = [:], order: [String] = []
            var cur: Date? = nil
            for m in rxPeng.finditer(t) {
                if m.g(1) != nil { cur = todate(m.gs(2)); continue }
                let nik = m.gs(4)
                let e = Pengurus(nama: m.gs(3).py_strip, nik: nik, alamat: m.gs(5).py_strip,
                                 upd: cur ?? utc.date(from: DateComponents(year: 1900, month: 1, day: 1))!)
                if let old = peng[nik] { if e.upd > old.upd { peng[nik] = e } }
                else { peng[nik] = e; order.append(nik) }
            }
            d.pengurus = order.map { peng[$0]! }    // dict keeps first-insertion order, as in Python
        } else {
            for m in rxInd.finditer(t) {
                var npwp = m.gs(3)
                if Set(npwp).isSubset(of: ["0"]) { npwp = "" }   // blank or all-zero NPWP = not reported
                let cols = rxSpaces2.split(m.gs(1).py_strip)
                let pel = rxSlashEnd.sub(cols.last!, "").py_strip
                var id = Ident()
                id.nama = cols[0].py_strip; id.nik = m.gs(2); id.npwp = npwp; id.tgl = m.gs(4)
                id.pelapor = pel; id.alamat = address(t, m.end)
                d.ids.append(id)
            }
        }
        var facs: [Facility] = []
        for (i, pgs) in pages.enumerated() {
            let pg = pgs as NSString
            for m in rxKredit.finditer(pg) {
                var blk = pg.substring(from: m.end)
                let e = blk.py_find("\nAgunan")
                blk = blk.py_slice(nil, e > 0 ? e : nil)
                let b = blk as NSString
                let hdr = rxHdr.search(b)
                var pairs: [(Int, Int)] = []
                for r in rxRows.finditer(b) {
                    let n = r.gs(1).split(whereSeparator: { $0.isWhitespace }).map { Int($0)! }
                    var k = 0
                    while k + 1 < n.count { pairs.append((n[k], n[k + 1])); k += 2 }
                }
                let last12 = pairs.suffix(12).map { $0.0 }
                let akhir = field(b, "Tanggal Akad Akhir", date: true), awal = field(b, "Tanggal Akad Awal", date: true)
                let mu = todate(field(b, "Tanggal Mulai", date: true)), jt = todate(field(b, "Tanggal Jatuh Tempo", date: true))
                let kq = field(b, "Kualitas")
                let kn: Int? = kq.first.flatMap { $0.isASCII && $0.isNumber ? Int(String($0)) : nil }
                let pr = field(b, "Suku Bunga/Imbalan").replacingOccurrences(of: "%", with: "").py_strip
                var tenor: Int? = nil
                if let mu, let jt {
                    let a = utc.dateComponents([.year, .month], from: mu), z = utc.dateComponents([.year, .month], from: jt)
                    tenor = (z.year! - a.year!) * 12 + (z.month! - a.month!)
                }
                let frek = field(b, "Frekuensi Restrukturisasi")
                facs.append(Facility(
                    page: i + 1,
                    bank: hdr.map { rxBankCode.sub($0.gs(1), "") } ?? "",
                    out: hdr.flatMap { money($0.gs(3)) },
                    kondisi: field(b, "Kondisi"),
                    plafon: money(field(b, "Plafon")),
                    pricing: pr.isEmpty ? nil : Double(pr.replacingOccurrences(of: ",", with: "."))! / 100,
                    guna: field(b, "Jenis Penggunaan"),
                    jenis: "Kredit/Pembiayaan - " + field(b, "Jenis Kredit/Pembiayaan"),
                    akad: todate(akhir.isEmpty ? awal : akhir), jt: jt, tenor: tenor,
                    kolw: last12.isEmpty ? kn : last12.max(), koln: kn,
                    restr: (frek == "" || frek == "0") ? "Tidak" : "Ya", rke: Int(frek.isEmpty ? "0" : frek) ?? 0,
                    review: akhir.isEmpty && awal.isEmpty))
            }
        }
        d.active = facs.filter { $0.kondisi == "Fasilitas Aktif" }
        if let rb = rxBaki.search(t) {
            d.ringkasan = money(rb.gs(1).split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? "")
        }
        return d
    }

    // MARK: group_ids (FR-RUL-3)
    static func nname(_ x: String?) -> String { Rx("[^A-Z0-9]").sub((x ?? "").uppercased(), "") }
    static let rxTok = Rx(#"[A-Z]+|\d+"#)
    static func naddr(_ x: String?) -> String {
        let up = (x ?? "").uppercased() as NSString
        let toks = rxTok.finditer(up).map { m -> String in
            let s = m.whole
            return s.allSatisfy(\.isNumber) ? String(Int(s) ?? 0) : s     // str(int(t)) drops leading zeros
        }
        return toks.sorted { Array($0.unicodeScalars.map(\.value)).lexicographicallyPrecedes($1.unicodeScalars.map(\.value)) }.joined(separator: " ")
    }
    static func norm(_ x: String?) -> String { Rx(#"\s+"#).sub(x ?? "", " ").py_strip.lowercased() }

    /// One group per distinct identity. Individual: same name, NIK and DOB, and NPWP equal or not
    /// reported. Business: same NPWP. Each group keeps the lenders (Pelapor) that reported it.
    static func groupIds(_ d: Debtor) -> [Ident] {
        var groups: [Ident] = []
        for i in d.ids {
            let idx = groups.firstIndex { g in
                if d.business { return g.npwp == i.npwp }
                return g.nik == i.nik && g.tgl == i.tgl && nname(g.nama) == nname(i.nama)
                    && (g.npwps.isEmpty || i.npwp.isEmpty || g.npwps.contains(i.npwp))
            }
            var k: Int
            if let idx { k = idx } else {
                var g = i; g.pelapors = []; g.npwps = []; g.alamats = []
                groups.append(g); k = groups.count - 1
            }
            if !i.alamat.isEmpty && !groups[k].alamats.map(naddr).contains(naddr(i.alamat)) { groups[k].alamats.append(i.alamat) }
            if !i.npwp.isEmpty && !groups[k].npwps.contains(i.npwp) { groups[k].npwps.append(i.npwp) }
            if !i.pelapor.isEmpty { groups[k].pelapors.insert(norm(i.pelapor)) }
        }
        return groups
    }
}
