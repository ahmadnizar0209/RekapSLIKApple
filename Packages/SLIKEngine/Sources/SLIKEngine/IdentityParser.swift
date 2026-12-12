// Reads identity blocks per lender (PoC Parser.swift, identity half; patterns unchanged):
// - Individu: Nama, NIK, NPWP, date of birth, reporting lender, address (street may wrap, then
//   Kelurahan, Kecamatan, Kab/Kota, Kode Pos cut at the header positions)
// - Badan Usaha: NPWP, deed number, founding date, pengurus with NIK and address (newest update kept)
import Foundation

/// One identity block as printed by one lender (before grouping with rule D3-3).
public struct IdentityBlock: Sendable, Hashable {
    public var nama: String?
    public var nik = ""
    public var npwp = ""
    public var tanggal = ""
    public var akta = ""
    public var pelapor = ""
    public var alamat = ""
    public init() {}
}

public struct ParsedIdentities: Sendable, Hashable {
    public var debtorName: String
    public var blocks: [IdentityBlock]
    public var pengurus: [Pengurus]
}

public enum IdentityParser {
    static let rxNama = Rx(#"^Nama\s.*\n(.+?)(?:\s{2,}|$)"#, multiline: true)
    static let rxBU = Rx(#"^(Nama Debitur\s+NPWP.*)\n\s*\n(.+)\n(.+)"#, multiline: true)
    static let rxNPWP = Rx(#"\s(\d{15,16})\s"#)
    static let rxAkta = Rx(#"(\S+)\s*/"#)
    static let rxPeng = Rx(#"(\d+ - .+?) / (\d{2} [A-Z][a-z]+ \d{4})|^\s+Pemilik\s*\n(\S.+?)\s{2,}(\d{6,16})\s{2,}.*\n(?:\s*\n)?Alamat.*\n(?:\s*\n)?(\S.+?)(?:\s{2,}|$)"#, multiline: true)
    static let rxInd = Rx(#"^(.*NIK /.*)\n\s+(\d{16})(?:\s+(\d{15,16}))?\s+(\d{2} [A-Z][a-z]+ \d{4})"#, multiline: true)
    static let rxSpaces2 = Rx(#"\s{2,}"#)
    static let rxSlashEnd = Rx(#"\s*/\s*$"#)
    static let rxAlamatHdr = Rx(#"^(Alamat\s+Kelurahan.*)$"#, multiline: true)

    public static func parse(_ text: String, business: Bool) -> ParsedIdentities {
        let t = text as NSString
        let name = rxNama.search(t)?.gs(1).py_strip ?? ""
        var blocks: [IdentityBlock] = []
        var pengurus: [Pengurus] = []
        if business {
            for m in rxBU.finditer(t) {
                let h = m.gs(1), l1 = m.gs(2)
                var l2 = m.gs(3)
                let c0 = h.py_find("No/Tgl Akta"), c1 = h.py_find("Pelapor")
                let npwp = rxNPWP.search(l1)
                let akta = c0 > 0 ? rxAkta.search(l1.py_slice(c0 - 2, c1 - 1)) : nil
                l2 = c0 > 0 ? l2.py_slice(c0 - 2, c1 + 2) : l2
                let dt = ValueParsers.rxDate.search(l2)
                var b = IdentityBlock()
                b.npwp = npwp?.gs(1) ?? ""; b.akta = akta?.gs(1) ?? ""; b.tanggal = dt?.whole ?? ""
                blocks.append(b)
            }
            var byNIK: [String: Pengurus] = [:], order: [String] = []
            var current: Date? = nil
            let epoch = ValueParsers.utc.date(from: DateComponents(year: 1900, month: 1, day: 1))!
            for m in rxPeng.finditer(t) {
                if m.g(1) != nil { current = ValueParsers.iDebDate(m.gs(2)); continue }
                let nik = m.gs(4)
                let e = Pengurus(nama: m.gs(3).py_strip, nik: nik, alamat: m.gs(5).py_strip, updated: current ?? epoch)
                if let old = byNIK[nik] { if e.updated > old.updated { byNIK[nik] = e } }
                else { byNIK[nik] = e; order.append(nik) }
            }
            pengurus = order.map { byNIK[$0]! }    // first-insertion order, as in the prototype
        } else {
            for m in rxInd.finditer(t) {
                let cols = rxSpaces2.split(m.gs(1).py_strip)
                var b = IdentityBlock()
                b.nama = cols[0].py_strip
                b.nik = m.gs(2)
                b.npwp = ValueParsers.reportedNPWP(m.gs(3))
                b.tanggal = m.gs(4)
                b.pelapor = rxSlashEnd.sub(cols.last ?? "", "").py_strip
                b.alamat = address(t, m.end)
                blocks.append(b)
            }
        }
        return ParsedIdentities(debtorName: name, blocks: blocks, pengurus: pengurus)
    }

    /// Alamat block after an identity line: street (may wrap) + Kelurahan, Kecamatan, Kab/Kota, Kode Pos.
    static func address(_ t: NSString, _ pos: Int) -> String {
        guard let h = rxAlamatHdr.search(t, from: pos), h.start - pos <= 400 else { return "" }
        let hdr = h.gs(1)
        let cut = ["Kelurahan", "Kecamatan", "Kabupaten", "Kode Pos", "Negara"].map { hdr.py_find($0) }
        var lines: [String] = []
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
}
