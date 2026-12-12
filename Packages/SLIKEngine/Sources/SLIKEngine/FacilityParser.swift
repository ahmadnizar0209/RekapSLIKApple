// Reads the facility blocks ("Kredit/Pembiayaan" up to "Agunan"): lender, Baki Debet, fields,
// Kondisi, the 24-month Kol history, the page number, and the Ringkasan Fasilitas Baki Debet total.
// PoC Parser.swift, facility half; patterns unchanged.
import Foundation

/// One facility block as printed (all conditions, before the active filter).
public struct FacilityRecord: Sendable, Hashable {
    public var page: Int
    public var bank: String
    public var bakiDebet: Rupiah?
    public var kondisi: String
    public var plafon: Rupiah?
    public var pricing: Double?
    public var kegunaan: String
    public var jenis: String
    public var akad: Date?
    public var jatuhTempo: Date?
    public var tenor: Int?
    /// Worst Kol of the last 12 months of history (falls back to the current Kol when the history is empty).
    public var kolTerburuk: Int?
    public var kolTerkini: Int?
    public var restrukturisasi: String
    public var restrukturKe: Int?
    /// Both contract dates (Akhir and Awal) are empty.
    public var akadEmpty: Bool
    /// A printed value could not be read (left blank).
    public var unreadable: Bool
    /// A value looks unusual (negative tenor, Kol outside 1...5).
    public var unusual: Bool
}

public struct ParsedFacilities: Sendable, Hashable {
    public var records: [FacilityRecord]
    public var ringkasan: Rupiah?
}

public enum FacilityParser {
    static let rxKredit = Rx(#"^Kredit/Pembiayaan\s*\n"#, multiline: true)
    static let rxHdr = Rx(#"Pelapor.*\n\s*\n?\s*(\d+ - .+?)\s{2,}(.+?)\s{2,}(Rp [\d.,]+)\s{2,}(.+)"#)
    static let rxRows = Rx(#"^(?:Tunggakan)?\s+((?:\d+\s+\d+\s+){2,}\d+\s+\d+)\s*$"#, multiline: true)
    static let rxBankCode = Rx(#"^\d+ - "#)
    static let rxBaki = Rx(#"^Baki Debet\s+(.+)$"#, multiline: true)

    public static func parse(_ text: String, isCancelled: () -> Bool = { false }) throws -> ParsedFacilities {
        let pages = text.components(separatedBy: "\u{0C}")
        var records: [FacilityRecord] = []
        for (i, pgs) in pages.enumerated() {
            if isCancelled() { throw EngineError.cancelled }
            let pg = pgs as NSString
            for m in rxKredit.finditer(pg) {
                var blk = pg.substring(from: m.end)
                let e = blk.py_find("\nAgunan")
                blk = blk.py_slice(nil, e > 0 ? e : nil)
                records.append(record(blk as NSString, page: i + 1))
            }
        }
        var ringkasan: Rupiah? = nil
        if let rb = rxBaki.search(text as NSString) {
            ringkasan = ValueParsers.amount(rb.gs(1).split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? "")
        }
        return ParsedFacilities(records: records, ringkasan: ringkasan)
    }

    static func record(_ b: NSString, page: Int) -> FacilityRecord {
        let field = { (label: String, date: Bool) in ValueParsers.field(b, label, date: date) }
        var unreadable = false, unusual = false
        let hdr = rxHdr.search(b)
        var pairs: [(Int, Int)] = []
        for r in rxRows.finditer(b) {
            let n = r.gs(1).split(whereSeparator: { $0.isWhitespace }).compactMap { Int($0) }
            var k = 0
            while k + 1 < n.count { pairs.append((n[k], n[k + 1])); k += 2 }
        }
        let last12 = pairs.suffix(12).map { $0.0 }
        let akhir = field("Tanggal Akad Akhir", true), awal = field("Tanggal Akad Awal", true)
        let mulai = ValueParsers.iDebDate(field("Tanggal Mulai", true))
        let jt = ValueParsers.iDebDate(field("Tanggal Jatuh Tempo", true))
        let kq = field("Kualitas", false)
        let kn: Int? = kq.first.flatMap { $0.isASCII && $0.isNumber ? Int(String($0)) : nil }
        if !kq.isEmpty && kn == nil { unreadable = true }
        let prText = field("Suku Bunga/Imbalan", false)
        let pricing = ValueParsers.percent(prText)
        if pricing == nil && !prText.replacingOccurrences(of: "%", with: "").py_strip.isEmpty { unreadable = true }
        var tenor: Int? = nil
        if let mulai, let jt {
            let a = ValueParsers.utc.dateComponents([.year, .month], from: mulai)
            let z = ValueParsers.utc.dateComponents([.year, .month], from: jt)
            tenor = (z.year! - a.year!) * 12 + (z.month! - a.month!)
            if tenor! < 0 { unusual = true }
        }
        let frek = field("Frekuensi Restrukturisasi", false)
        let rke = frek.isEmpty ? 0 : ValueParsers.integer(frek)
        if rke == nil { unreadable = true }
        let plafonText = field("Plafon", false)
        let plafon = ValueParsers.amount(plafonText)
        if plafon == nil && !plafonText.replacingOccurrences(of: "Rp", with: "").py_strip.isEmpty { unreadable = true }
        let baki = hdr.flatMap { ValueParsers.amount($0.gs(3)) }
        if hdr != nil && baki == nil { unreadable = true }
        let kolw = last12.isEmpty ? kn : last12.max()
        for k in [kolw, kn].compactMap({ $0 }) where !(1...5).contains(k) { unusual = true }
        return FacilityRecord(
            page: page,
            bank: hdr.map { rxBankCode.sub($0.gs(1), "") } ?? "",
            bakiDebet: baki,
            kondisi: field("Kondisi", false),
            plafon: plafon,
            pricing: pricing,
            kegunaan: field("Jenis Penggunaan", false),
            jenis: "Kredit/Pembiayaan - " + field("Jenis Kredit/Pembiayaan", false),
            akad: ValueParsers.iDebDate(akhir.isEmpty ? awal : akhir),
            jatuhTempo: jt,
            tenor: tenor,
            kolTerburuk: kolw,
            kolTerkini: kn,
            restrukturisasi: (frek == "" || frek == "0") ? "Tidak" : "Ya",
            restrukturKe: rke,
            akadEmpty: akhir.isEmpty && awal.isEmpty,
            unreadable: unreadable,
            unusual: unusual)
    }
}
