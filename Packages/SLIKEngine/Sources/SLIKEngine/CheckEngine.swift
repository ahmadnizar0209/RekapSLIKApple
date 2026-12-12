// Total check (Cocok / Selisih), row flag reasons, and the warning lines under the Excel table.
import Foundation

public enum CheckEngine {
    /// Sum of all active outstanding (every identity) vs the iDeb's Ringkasan Fasilitas Baki Debet.
    public static func check(_ doc: RekapDocument) -> CheckResult {
        CheckResult(sumOutstanding: doc.facilities.reduce(Rupiah(0)) { $0 + ($1.outstanding ?? 0) }, iDebTotal: doc.ringkasan)
    }

    /// Message ID of the first flag reason of a row (shown in the side panel).
    public static func messageID(for reason: FlagReason) -> String {
        switch reason {
        case .akadEmpty: "M-313"
        case .unreadable, .noIdentity: "M-314"
        case .unusual: "M-315"
        }
    }

    /// Excel check line under the table.
    public static func checkLine(_ doc: RekapDocument) -> String {
        "Cek Total Outstanding vs Baki Debet Ringkasan Fasilitas: \(check(doc).excelWord)"
    }

    /// "Perhatian:" lines for one identity sheet (multi-identity and multi-address warnings).
    public static func warningLines(_ doc: RekapDocument, identity k: Int) -> [String] {
        var warn: [String] = []
        let n = doc.identities.count
        if n > 1 {
            warn.append("iDeb ini memuat \(n) identitas berbeda (nama/NIK/NPWP/tanggal lahir). Sheet ini identitas ke-\(k + 1); pastikan apakah orang yang sama.")
        }
        if doc.debtorType == .individu, doc.identities.indices.contains(k), doc.identities[k].alamats.count > 1 {
            warn.append("Pelapor melaporkan \(doc.identities[k].alamats.count) alamat berbeda untuk identitas ini. Mohon cek manual.")
        }
        return warn.map { "Perhatian: " + $0 }
    }
}
