// Confirms the file is an iDeb (SLIK header and "Nomor Laporan"), detects the page format
// (2022 letter vs A4), detects Individu / Badan Usaha, and rejects layouts the parsers do not
// recognise (M-905).
import Foundation

public struct Classification: Sendable, Hashable {
    public var debtorType: DebtorType
    public var format: IDebFormat
}

public enum DocumentClassifier {
    static let headerMarkers = ["Sistem Layanan Informasi Keuangan", "Nomor Laporan"]
    static let rxIndividualBlock = IdentityParser.rxInd
    static let rxBusinessBlock = IdentityParser.rxBU

    /// Text-based checks. `pages` give the page size for the format; pass [] when unknown.
    public static func classify(text: String, pages: [PageGlyphs]) throws -> Classification {
        // Header: both markers must appear on the first pages.
        let head = text.py_slice(nil, 20_000)
        guard headerMarkers.allSatisfy({ head.contains($0) }) else { throw EngineError.notIDeb }
        let type = detectType(text)
        // Unknown layout: the debtor name block is missing, or the iDeb has facility sections but none of
        // the identity blocks the parsers rely on (an iDeb without facilities may have no identity block).
        let t = text as NSString
        guard IdentityParser.rxNama.search(t) != nil else { throw EngineError.unknownLayout }
        if FacilityParser.rxKredit.search(t) != nil {
            switch type {
            case .individu: guard rxIndividualBlock.search(t) != nil else { throw EngineError.unknownLayout }
            case .badanUsaha: guard rxBusinessBlock.search(t) != nil else { throw EngineError.unknownLayout }
            }
        }
        return Classification(debtorType: type, format: format(of: pages.first))
    }

    /// Badan Usaha when the first part of the iDeb has the business identity labels (PoC rule).
    public static func detectType(_ text: String) -> DebtorType {
        let head = text.py_slice(nil, 6000)
        return head.contains("Nama Debitur") && head.contains("Bentuk BU") ? .badanUsaha : .individu
    }

    /// Letter (612 x 792 pt) or A4 (595 x 842 pt), either orientation, 6 pt tolerance.
    public static func format(of page: PageGlyphs?) -> IDebFormat {
        guard let p = page else { return .other }
        let a = min(p.width, p.height), b = max(p.width, p.height)
        func near(_ x: Double, _ y: Double) -> Bool { abs(x - y) <= 6 }
        if near(a, 612) && near(b, 792) { return .letter2022 }
        if near(a, 595) && near(b, 842) { return .a4 }
        return .other
    }
}
