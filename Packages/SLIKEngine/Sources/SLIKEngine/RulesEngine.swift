// Fills the 16 output columns (PoC Builder.write rules):
// - included conditions: Fasilitas Aktif, Hapus Buku / Dihapusbukukan / Write Off, and Hapus Tagih
// - every current Kol 5 or last-12-month Kol 5 is included regardless of facility condition
// - Plafond = Plafon; Outstanding = Baki Debet; Pricing = Suku Bunga/Imbalan
// - Tanggal Akad Termuda = Tanggal Akad Akhir, falling back to Tanggal Akad Awal (both empty -> flag)
// - Tenor = months from Tanggal Mulai to Tanggal Jatuh Tempo
// - Kol Terburuk = worst Kol of the last 12 months of history (current Kol when the history is empty);
//   Kol Terkini = current Kol
// - Flag Restrukturisasi / Restruktur Ke- from Frekuensi Restrukturisasi
// - per identity: Jumlah Kreditur (distinct lenders), Total Outstanding, Kol Terburuk 12 Bulan,
//   Flag Restrukturisasi
// Kredit/Pembiayaan and Garansi Yang Diberikan blocks are read (the Ringkasan Baki Debet total counts
// both). Irrevocable L/C, Surat Berharga and Fasilitas Lain are not read yet (no sample iDeb has them).
import Foundation

public enum RulesEngine {
    public static let activeCondition = "Fasilitas Aktif"

    /// Conditions requested for the recap. Matching is case-insensitive and treats punctuation or
    /// repeated whitespace as word separators (for example, "Write-Off" matches "write off").
    public static func includes(condition: String) -> Bool {
        let words = condition.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        return [activeCondition.lowercased(), "hapus buku", "dihapusbukukan", "write off", "hapus tagih"]
            .contains(words.joined(separator: " "))
    }

    /// Includes requested facility conditions and all current or last-12-month Kol 5 records.
    public static func includes(_ record: FacilityRecord) -> Bool {
        includes(condition: record.kondisi) || record.kolTerkini == 5 || record.kolTerburuk == 5
    }

    /// Facilities matching an inclusion rule, each assigned to one identity, with row flags.
    public static func facilities(from records: [FacilityRecord], identities: [Identity]) -> [Facility] {
        var out: [Facility] = []
        for r in records where includes(r) {
            let owner = IdentityGrouper.owner(bank: r.bank, identities: identities)
            var flags: [FlagReason] = []
            if r.akadEmpty { flags.append(.akadEmpty) }
            if r.unreadable { flags.append(.unreadable) }
            if r.unusual { flags.append(.unusual) }
            if owner == nil && identities.count > 1 { flags.append(.noIdentity) }
            out.append(Facility(
                id: out.count, identityIndex: owner ?? 0, page: r.page, namaBank: r.bank,
                plafond: r.plafon, outstanding: r.bakiDebet, pricing: r.pricing, kegunaan: r.kegunaan,
                jenisFasilitas: r.jenis, tanggalAkadTermuda: r.akad, tanggalJatuhTempo: r.jatuhTempo,
                tenor: r.tenor, kolTerburuk: r.kolTerburuk, kolTerkini: r.kolTerkini,
                flagRestrukturisasi: r.restrukturisasi, restrukturKe: r.restrukturKe, jaminan: r.jaminan, flags: flags))
        }
        return out
    }

    /// Summary tiles of one identity sheet.
    public static func summary(_ act: [Facility]) -> IdentitySummary {
        IdentitySummary(
            jumlahKreditur: Set(act.map(\.namaBank)).count,
            totalOutstanding: act.reduce(Rupiah(0)) { $0 + ($1.outstanding ?? 0) },
            kolTerburuk: act.compactMap(\.kolTerburuk).filter { $0 != 0 }.max(),
            restrukturisasi: act.contains { $0.flagRestrukturisasi == "Ya" },
            facilityCount: act.count)
    }

    /// Tenor in months between two dates (nil when either is missing).
    public static func tenor(from start: Date?, to end: Date?) -> Int? {
        guard let start, let end else { return nil }
        let a = ValueParsers.utc.dateComponents([.year, .month], from: start)
        let z = ValueParsers.utc.dateComponents([.year, .month], from: end)
        return (z.year! - a.year!) * 12 + (z.month! - a.month!)
    }
}
