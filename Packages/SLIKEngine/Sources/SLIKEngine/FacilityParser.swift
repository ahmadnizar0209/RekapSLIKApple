// Reads facility fields, the 24-month Kol history, and the complete Agunan section. Agunan can span
// several PDF pages; each item becomes "Jenis Agunan ; Bukti Kepemilikan" in source order.
// PoC Parser.swift, facility half; patterns unchanged.
// Also reads "Garansi Yang Diberikan" blocks (bank guarantees): Nominal is the outstanding, Tanggal
// Diterbitkan starts the tenor, Tujuan Garansi fills Kegunaan, no pricing or restructuring is printed.
// A block also ends at the next section header, so an empty section never borrows the next one's fields.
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
    /// Agunan items joined on one line for the Jaminan column.
    public var jaminan: String?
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
    // Newer iDeb layouts indent section headings by a few spaces. Keep the match anchored to a
    // complete line, but do not require the heading to start in the first text column.
    static let rxKredit = Rx(#"^[ \t]*Kredit/Pembiayaan[ \t]*\n"#, multiline: true)
    static let rxGlobalKredit = Rx(#"(?:^|\x{000C})[ \t]*Kredit/Pembiayaan[ \t]*\n"#, multiline: true)
    static let rxHdr = Rx(#"Pelapor.*\n\s*\n?\s*(\d+ - .+?)\s{2,}(.+?)\s{2,}(Rp [\d.,]+)\s{2,}(.+)"#)
    static let rxRows = Rx(#"^(?:Tunggakan)?\s+((?:\d+\s+\d+\s+){2,}\d+\s+\d+)\s*$"#, multiline: true)
    static let rxBankCode = Rx(#"^\d+ - "#)
    static let rxBaki = Rx(#"^Baki Debet\s+(.+)$"#, multiline: true)
    static let rxGaransi = Rx(#"^[ \t]*Garansi Yang Diberikan[ \t]*\n"#, multiline: true)
    static let rxGaransiHdr = Rx(#"Nama LJK.*\n\s*\n?\s*(\d+ - .+?)\s{2,}(.+?)\s{2,}(Rp [\d.,]+)"#)
    /// Kol history of a guarantee: one Kol per month (no days-past-due column).
    static let rxGaransiRows = Rx(#"^\s+(\d(?:\s+\d)+)\s*$"#, multiline: true)
    /// Section headers that end a block (the iDeb spells the L/C header "Irrecovable").
    static let rxNextSection = Rx(#"^[ \t]*(?:Kredit/Pembiayaan|Irre[cv]o[cv]able L/C|Garansi Yang Diberikan|Surat Berharga|Fasilitas Lain(?:nya)?)[ \t]*$"#, multiline: true)
    /// Same boundary as rxNextSection, but the full document has a form-feed immediately before the
    /// first line of each new page, which ICU deliberately does not treat as a Unix line separator.
    static let rxGlobalNextSection = Rx(#"(?:^|\x{000C})[ \t]*(?:Kredit/Pembiayaan|Irre[cv]o[cv]able L/C|Garansi Yang Diberikan|Surat Berharga|Fasilitas Lain(?:nya)?)[ \t]*$"#, multiline: true)
    static let rxAgunan = Rx(#"^[ \t]*Agunan[ \t]*$"#, multiline: true)
    static let rxPenjamin = Rx(#"^[ \t]*Penjamin[ \t]*$"#, multiline: true)
    static let rxAgunanEntry = Rx(#"(?:^|\x{000C})[ \t]*Jenis Agunan[ \t]{2,}Nilai Agunan(?:[ \t]{2,}.*)?$"#, multiline: true)
    static let rxAgunanType = Rx(#"^[ \t]*(\S(?:.*?\S)?)(?=[ \t]{2,}|[ \t]*$)"#, multiline: true)

    /// Text after `start` up to "\nAgunan" or the next section header, whichever comes first.
    static func block(_ pg: NSString, from start: Int) -> NSString {
        var blk = pg.substring(from: start)
        let e = blk.py_find("\nAgunan")
        blk = blk.py_slice(nil, e > 0 ? e : nil)
        if let n = rxNextSection.search(blk as NSString) { blk = blk.py_slice(nil, n.start) }
        return blk as NSString
    }

    public static func parse(_ text: String, isCancelled: () -> Bool = { false }) throws -> ParsedFacilities {
        let pages = text.components(separatedBy: "\u{0C}")
        let jaminan = try collateralValues(text, isCancelled: isCancelled)
        var creditIndex = 0
        var records: [FacilityRecord] = []
        for (i, pgs) in pages.enumerated() {
            if isCancelled() { throw EngineError.cancelled }
            let pg = pgs as NSString
            for m in rxKredit.finditer(pg) {
                let value = creditIndex < jaminan.count ? jaminan[creditIndex] : nil
                records.append(record(block(pg, from: m.end), page: i + 1, jaminan: value))
                creditIndex += 1
            }
            for m in rxGaransi.finditer(pg) {
                let blk = block(pg, from: m.end)
                // An empty section (header only) has no lender line: nothing to read.
                guard let hdr = rxGaransiHdr.search(blk) else { continue }
                records.append(guarantee(blk, header: hdr, page: i + 1))
            }
        }
        var ringkasan: Rupiah? = nil
        if let rb = rxBaki.search(text as NSString) {
            ringkasan = ValueParsers.amount(rb.gs(1).split(whereSeparator: { $0.isWhitespace }).last.map(String.init) ?? "")
        }
        return ParsedFacilities(records: records, ringkasan: ringkasan)
    }

    /// One Jaminan cell per Kredit/Pembiayaan block. The range ends at the next facility section,
    /// not at a page boundary, because long Agunan lists continue on later pages.
    static func collateralValues(_ text: String, isCancelled: () -> Bool = { false }) throws -> [String?] {
        let source = text as NSString
        let credits = rxGlobalKredit.finditer(source)
        var result: [String?] = []
        result.reserveCapacity(credits.count)
        for credit in credits {
            if isCancelled() { throw EngineError.cancelled }
            let end = rxGlobalNextSection.search(source, from: credit.end)?.start ?? source.length
            let facility = source.substring(with: NSRange(location: credit.end, length: end - credit.end)) as NSString
            guard let agunan = rxAgunan.search(facility),
                  let penjamin = rxPenjamin.search(facility, from: agunan.end), penjamin.start > agunan.end else {
                result.append(nil)
                continue
            }
            let body = facility.substring(with: NSRange(location: agunan.end, length: penjamin.start - agunan.end)) as NSString
            let headers = rxAgunanEntry.finditer(body)
            var items: [String] = []
            var seenNumbers: Set<String> = []
            for (index, header) in headers.enumerated() {
                let itemEnd = index + 1 < headers.count ? headers[index + 1].start : body.length
                let item = body.substring(with: NSRange(location: header.end, length: itemEnd - header.end)) as NSString
                guard let type = rxAgunanType.search(item)?.gs(1).py_strip, !type.isEmpty else { continue }
                let number = ValueParsers.field(item, "Nomor Agunan")
                if !number.isEmpty && !seenNumbers.insert(number).inserted { continue }
                let proof = ValueParsers.field(item, "Bukti Kepemilikan")
                items.append(proof.isEmpty ? type : "\(type) ; \(proof)")
            }
            result.append(items.isEmpty ? nil : items.joined(separator: "; "))
        }
        return result
    }

    static func record(_ b: NSString, page: Int, jaminan: String? = nil) -> FacilityRecord {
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
            jaminan: jaminan,
            akadEmpty: akhir.isEmpty && awal.isEmpty,
            unreadable: unreadable,
            unusual: unusual)
    }

    static func guarantee(_ b: NSString, header hdr: RxMatch, page: Int) -> FacilityRecord {
        let field = { (label: String, date: Bool) in ValueParsers.field(b, label, date: date) }
        var unreadable = false, unusual = false
        let kols = rxGaransiRows.finditer(b).flatMap { r in
            r.gs(1).split(whereSeparator: { $0.isWhitespace }).compactMap { Int($0) }
        }
        let last12 = Array(kols.suffix(12))
        let akhir = field("Tanggal Akad Akhir", true), awal = field("Tanggal Akad Awal", true)
        let terbit = ValueParsers.iDebDate(field("Tanggal Diterbitkan", true))
        let jt = ValueParsers.iDebDate(field("Tanggal Jatuh Tempo", true))
        let kq = field("Kualitas", false)
        let kn: Int? = kq.first.flatMap { $0.isASCII && $0.isNumber ? Int(String($0)) : nil }
        if !kq.isEmpty && kn == nil { unreadable = true }
        let tenor = RulesEngine.tenor(from: terbit, to: jt)
        if let t = tenor, t < 0 { unusual = true }
        let plafonText = field("Plafon", false)
        let plafon = ValueParsers.amount(plafonText)
        if plafon == nil && !plafonText.replacingOccurrences(of: "Rp", with: "").py_strip.isEmpty { unreadable = true }
        let baki = ValueParsers.amount(hdr.gs(3))
        if baki == nil { unreadable = true }
        let kolw = last12.isEmpty ? kn : last12.max()
        for k in [kolw, kn].compactMap({ $0 }) where !(1...5).contains(k) { unusual = true }
        return FacilityRecord(
            page: page,
            bank: rxBankCode.sub(hdr.gs(1), ""),
            bakiDebet: baki,
            kondisi: field("Kondisi", false),
            plafon: plafon,
            pricing: nil,
            kegunaan: field("Tujuan Garansi", false),
            jenis: "Garansi Yang Diberikan - " + field("Jenis Garansi", false),
            akad: ValueParsers.iDebDate(akhir.isEmpty ? awal : akhir),
            jatuhTempo: jt,
            tenor: tenor,
            kolTerburuk: kolw,
            kolTerkini: kn,
            restrukturisasi: "Tidak",
            restrukturKe: 0,
            jaminan: nil,
            akadEmpty: akhir.isEmpty && awal.isEmpty,
            unreadable: unreadable,
            unusual: unusual)
    }
}
