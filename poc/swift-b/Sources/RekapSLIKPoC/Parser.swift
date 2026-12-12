import Foundation

/// Port of prototype-python/fill.py `parse`: iDeb layout text into debtor, identities, pengurus
/// and facilities. Kept close to the Python, line by line, so the two can be compared.

struct Day: Comparable, Hashable {
    var y: Int, m: Int, d: Int
    static func < (a: Day, b: Day) -> Bool { (a.y, a.m, a.d) < (b.y, b.m, b.d) }
    /// Excel serial date (1900 date system).
    var serial: Int {
        var c = DateComponents(); c.year = y; c.month = m; c.day = d
        let cal = Calendar(identifier: .gregorian)
        var utc = cal; utc.timeZone = TimeZone(identifier: "UTC")!
        let base = utc.date(from: DateComponents(year: 1899, month: 12, day: 30))!
        return utc.dateComponents([.day], from: base, to: utc.date(from: c)!).day!
    }
}

struct Identity {
    var nama = "", nik = "", npwp = "", tgl = "", pelapor = "", alamat = "", akta = "", key = ""
}

struct Pengurus { var nama: String; var nik: String; var alamat: String; var upd: Day }

struct Facility {
    var page: Int
    var bank: String
    var out: Int?
    var kondisi: String
    var plafon: Int?
    var pricing: Double?
    var guna: String
    var jenis: String
    var akad: Day?
    var jt: Day?
    var tenor: Int?
    var kolw: Int?
    var koln: Int?
    var restr: String
    var rke: Int
    var review: Bool
}

struct Debtor {
    var nama = ""
    var business = false
    var ids: [Identity] = []
    var pengurus: [Pengurus] = []
    var active: [Facility] = []
    var ringkasan: Int?
}

enum Parser {
    static let MON = ["Januari": 1, "Februari": 2, "Maret": 3, "April": 4, "Mei": 5, "Juni": 6, "Juli": 7,
                      "Agustus": 8, "September": 9, "Oktober": 10, "November": 11, "Desember": 12]
    static let DATE = #"(\d{2}) ([A-Z][a-z]+) (\d{4})"#
    static let dateRx = Rx(DATE)

    static func todate(_ s: String?) -> Day? {
        guard let s, let m = dateRx.fullmatch(s), let mon = MON[m.g(2)!] else { return nil }
        // Python: KeyError on an unknown month name; such text is not a date here.
        return Day(y: Int(m.g(3)!)!, m: mon, d: Int(m.g(1)!)!)
    }

    private static var fieldCache: [String: Rx] = [:]
    static func field(_ block: NSString, _ label: String, date: Bool = false) -> String {
        let rx = fieldCache[label] ?? {
            let r = Rx(#"(?<!\S)"# + Rx.escape(label) + #"[ \t]{2,}(\S(?:.*?\S)?)(?=[ \t]{2,}|$)"#, multiline: true)
            fieldCache[label] = r
            return r
        }()
        var v = rx.search(block).flatMap { $0.g(1)?.strip } ?? ""
        if date && dateRx.fullmatch(v) == nil { v = "" }
        return v
    }

    static func money(_ s: String) -> Int? {
        let t = s.replacingOccurrences(of: "Rp", with: "").strip
        if t.isEmpty { return nil }
        let head = t.components(separatedBy: ",")[0].replacingOccurrences(of: ".", with: "")
        return Int(head)
    }

    static let alamatHdr = Rx(#"^(Alamat\s+Kelurahan.*)$"#, multiline: true)

    /// Alamat block after an identity line: street (may wrap) + Kelurahan, Kecamatan, Kab/Kota, Kode Pos.
    static func address(_ t: NSString, _ pos: Int) -> String {
        guard let h = alamatHdr.search(t, from: pos), h.start - pos <= 400 else { return "" }
        let hdr = h.g(1)!
        let cut = ["Kelurahan", "Kecamatan", "Kabupaten", "Kode Pos", "Negara"].map { hdr.find($0) }
        var lines: [String] = []
        let rest = t.substring(from: h.end).components(separatedBy: "\n").dropFirst()
        for ln in rest {
            if ln.hasPrefix("Pekerjaan") || lines.count > 6 { break }
            if !ln.strip.isEmpty { lines.append(ln) }
        }
        guard let first = lines.first else { return "" }
        func seg(_ a: Int, _ b: Int) -> String { a > 0 ? first.py(a, b).strip : "" }
        let street = ([first.py(nil, cut[0]).strip] + lines.dropFirst().map { $0.strip }).joined(separator: " ")
        let parts = [street, seg(cut[0], cut[1]), seg(cut[1], cut[2]), seg(cut[2], cut[3]), seg(cut[3], cut[4])]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static let namaRx = Rx(#"^Nama\s.*\n(.+?)(?:\s{2,}|$)"#, multiline: true)
    static let bhIdRx = Rx(#"^(Nama Debitur\s+NPWP.*)\n\s*\n(.+)\n(.+)"#, multiline: true)
    static let npwpRx = Rx(#"\s(\d{15,16})\s"#)
    static let aktaRx = Rx(#"(\S+)\s*/"#)
    static let pengRx = Rx(#"(\d+ - .+?) / (\d{2} [A-Z][a-z]+ \d{4})|^\s+Pemilik\s*\n(\S.+?)\s{2,}(\d{6,16})\s{2,}.*\n(?:\s*\n)?Alamat.*\n(?:\s*\n)?(\S.+?)(?:\s{2,}|$)"#, multiline: true)
    static let indIdRx = Rx(#"^(.*NIK /.*)\n\s+(\d{16})(?:\s+(\d{15,16}))?\s+(\d{2} [A-Z][a-z]+ \d{4})"#, multiline: true)
    static let kreditRx = Rx(#"^Kredit/Pembiayaan\s*\n"#, multiline: true)
    static let facHdrRx = Rx(#"Pelapor.*\n\s*\n?\s*(\d+ - .+?)\s{2,}(.+?)\s{2,}(Rp [\d.,]+)\s{2,}(.+)"#)
    static let kolRowRx = Rx(#"^(?:Tunggakan)?\s+((?:\d+\s+\d+\s+){2,}\d+\s+\d+)\s*$"#, multiline: true)
    static let bakiRx = Rx(#"^Baki Debet\s+(.+)$"#, multiline: true)

    static func parse(_ text: String) -> Debtor {
        let t = text as NSString
        let pages = text.components(separatedBy: "\u{0C}")
        let head = text.py(nil, 6000)
        var d = Debtor()
        d.business = head.contains("Nama Debitur") && head.contains("Bentuk BU")
        d.nama = namaRx.search(t)?.g(1)?.strip ?? ""

        if d.business {
            for m in bhIdRx.all(t) {
                let h = m.g(1)!, l1 = m.g(2)!
                var l2 = m.g(3)!
                let c0 = h.find("No/Tgl Akta"), c1 = h.find("Pelapor")
                let npwp = npwpRx.search(l1)?.g(1)
                let akta = c0 > 0 ? aktaRx.search(l1.py(c0 - 2, c1 - 1))?.g(1) : nil
                l2 = c0 > 0 ? l2.py(c0 - 2, c1 + 2) : l2
                let dt = dateRx.search(l2)?.g(0)
                var i = Identity()
                i.key = npwp ?? ""; i.npwp = npwp ?? ""; i.akta = akta ?? ""; i.tgl = dt ?? ""
                d.ids.append(i)
            }
            var peng: [String: Pengurus] = [:]
            var order: [String] = []
            var cur: Day? = nil
            for m in pengRx.all(t) {
                if m.g(1) != nil { cur = todate(m.g(2)); continue }
                let nik = m.g(4)!
                let e = Pengurus(nama: m.g(3)!.strip, nik: nik, alamat: m.g(5)!.strip, upd: cur ?? Day(y: 1900, m: 1, d: 1))
                if let p = peng[nik] {
                    if e.upd > p.upd { peng[nik] = e }
                } else {
                    peng[nik] = e; order.append(nik)
                }
            }
            d.pengurus = order.map { peng[$0]! }
        } else {
            for m in indIdRx.all(t) {
                var npwp = m.g(3) ?? ""
                if Set(npwp).isSubset(of: ["0"]) { npwp = "" }   // blank or all-zero NPWP = not reported
                let cols = m.g(1)!.strip.reSplit(#"\s{2,}"#)
                let pel = cols.last!.sub(#"\s*/\s*$"#, "").strip
                var i = Identity()
                i.nama = cols[0].strip; i.nik = m.g(2)!; i.npwp = npwp; i.tgl = m.g(4)!; i.pelapor = pel
                i.alamat = address(t, m.end)
                d.ids.append(i)
            }
        }

        var facs: [Facility] = []
        for (pidx, pgs) in pages.enumerated() {
            let pg = pgs as NSString
            for m in kreditRx.all(pg) {
                var blk = pg.substring(from: m.end)
                let e = blk.find("\nAgunan")
                if e > 0 { blk = blk.py(nil, e) }
                let b = blk as NSString
                let hdr = facHdrRx.search(b)
                var pairs: [(Int, Int)] = []
                for r in kolRowRx.all(b) {
                    let n = r.g(1)!.pySplit.map { Int($0)! }
                    var k = 0
                    while k + 1 < n.count { pairs.append((n[k], n[k + 1])); k += 2 }
                }
                let last12 = pairs.suffix(12).map { $0.0 }
                let akhir = field(b, "Tanggal Akad Akhir", date: true), awal = field(b, "Tanggal Akad Awal", date: true)
                let mu = todate(field(b, "Tanggal Mulai", date: true)), jt = todate(field(b, "Tanggal Jatuh Tempo", date: true))
                let kq = field(b, "Kualitas")
                let kn: Int? = kq.first.flatMap { $0.isASCII && $0.isNumber ? Int(String($0)) : nil }
                let pr = field(b, "Suku Bunga/Imbalan").replacingOccurrences(of: "%", with: "").strip
                let fr = field(b, "Frekuensi Restrukturisasi")
                var tenor: Int? = nil
                if let mu, let jt { tenor = (jt.y - mu.y) * 12 + (jt.m - mu.m) }
                facs.append(Facility(
                    page: pidx + 1,
                    bank: hdr.map { $0.g(1)!.sub(#"^\d+ - "#, "") } ?? "",
                    out: hdr.flatMap { money($0.g(3)!) },
                    kondisi: field(b, "Kondisi"),
                    plafon: money(field(b, "Plafon")),
                    pricing: pr.isEmpty ? nil : Double(pr.replacingOccurrences(of: ",", with: "."))! / 100,
                    guna: field(b, "Jenis Penggunaan"),
                    jenis: "Kredit/Pembiayaan - " + field(b, "Jenis Kredit/Pembiayaan"),
                    akad: todate(akhir.isEmpty ? awal : akhir), jt: jt, tenor: tenor,
                    kolw: last12.max() ?? kn, koln: kn,
                    restr: (fr == "" || fr == "0") ? "Tidak" : "Ya", rke: Int(fr) ?? 0,
                    review: akhir.isEmpty && awal.isEmpty))
            }
        }
        d.active = facs.filter { $0.kondisi == "Fasilitas Aktif" }
        if let rb = bakiRx.search(t) { d.ringkasan = money(rb.g(1)!.pySplit.last ?? "") }
        return d
    }
}
