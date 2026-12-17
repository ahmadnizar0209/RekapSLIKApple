// Value types shared by every layer of RekapSLIK (engine, view models, writer).
// Everything here is memory only: nothing is stored or logged.
import Foundation

/// Money in rupiah, full precision (the iDeb's ",00" part is kept). Never floating point.
public typealias Rupiah = Decimal

/// Individu or Badan Usaha: chosen by the user and detected by the engine.
public enum DebtorType: String, Sendable, Hashable, Codable, CaseIterable {
    case individu
    case badanUsaha
}

/// Page format of the iDeb (detected from the first page size).
public enum IDebFormat: String, Sendable, Hashable, Codable {
    case letter2022     // 2022 letter-size layout
    case a4
    case other
}

/// Where a document came from.
public struct SourceInfo: Sendable, Hashable {
    public var fileName: String
    public var pageCount: Int
    public var fileSize: Int
    public var format: IDebFormat
    /// Part number from the footer "bagian ke X dari Y" (nil when the iDeb has no such footer).
    public var part: Int?
    /// Number of parts from that footer (Y).
    public var partCount: Int?
    public init(fileName: String, pageCount: Int, fileSize: Int, format: IDebFormat, part: Int? = nil, partCount: Int? = nil) {
        self.fileName = fileName; self.pageCount = pageCount; self.fileSize = fileSize; self.format = format
        self.part = part; self.partCount = partCount
    }
    /// The iDeb is one part of a larger report ("bagian ke X dari Y" with Y > 1). Its Ringkasan Fasilitas
    /// covers every part, so a difference against this file's facilities is expected.
    public var isMultiPart: Bool { (partCount ?? 1) > 1 }
}

/// One identity (one Excel sheet). Rule D3-3 decides when two identity blocks are the same identity.
public struct Identity: Sendable, Hashable {
    /// Individu: name from the identity block (nil when the block has none). Badan Usaha: nil.
    public var nama: String?
    public var nik: String = ""
    /// Individu: all reported NPWPs (joined with " / " in Excel). Badan Usaha: one NPWP.
    public var npwps: [String] = []
    /// Date of birth (Individu) or founding date (Badan Usaha), as printed ("27 Juni 2015").
    public var tanggal: String = ""
    public var akta: String = ""
    /// Every distinct address reported for this identity (address never splits an identity).
    public var alamats: [String] = []
    /// Normalised lender names that reported this identity (used to assign facilities).
    public var pelapors: Set<String> = []
    public init() {}
}

/// Management member of a Badan Usaha (deduplicated by NIK, newest update kept).
public struct Pengurus: Sendable, Hashable {
    public var nama: String
    public var nik: String
    public var alamat: String
    public var updated: Date
    public init(nama: String, nik: String, alamat: String, updated: Date) {
        self.nama = nama; self.nik = nik; self.alamat = alamat; self.updated = updated
    }
}

/// Why a row (or a document) needs a human check. Shown as "Perlu dicek" with a word, never colour alone.
public enum FlagReason: String, Sendable, Hashable, Codable {
    case akadEmpty          // M-313: both contract dates empty in the iDeb
    case unreadable         // M-314: a value could not be read
    case unusual            // M-315: a value looks unusual
    case noIdentity         // facility could not be matched to exactly one identity
}

/// The 16 template columns of the facility table (Excel columns B..Q).
public enum FacilityColumn: Int, Sendable, Hashable, Codable, CaseIterable {
    case no = 0, namaBank, plafond, outstanding, pricing, kegunaan, jenisFasilitas, tanggalAkadTermuda,
         tanggalJatuhTempo, tenor, kolTerburuk, kolTerkini, flagRestrukturisasi, restrukturKe, jaminan, halaman
    /// Excel column number (B = 2).
    public var excelColumn: Int { rawValue + 2 }
}

/// One active facility: one row of the Excel table.
public struct Facility: Sendable, Hashable, Identifiable {
    public var id: Int
    public var identityIndex: Int
    public var page: Int
    public var namaBank: String
    public var plafond: Rupiah?
    public var outstanding: Rupiah?
    /// Rate as a fraction (0.0906 = 9.06 %).
    public var pricing: Double?
    public var kegunaan: String
    public var jenisFasilitas: String
    public var tanggalAkadTermuda: Date?
    public var tanggalJatuhTempo: Date?
    public var tenor: Int?
    public var kolTerburuk: Int?
    public var kolTerkini: Int?
    /// "Ya" or "Tidak".
    public var flagRestrukturisasi: String
    public var restrukturKe: Int?
    public var jaminan: String?
    public var flags: [FlagReason] = []
    /// Columns changed by the user (filled with the "edited" colour in Excel).
    public var edited: Set<FacilityColumn> = []
    /// "Tandai sudah dicek": removes the row from the flag count, keeps the reason visible.
    public var checked: Bool = false

    public init(id: Int, identityIndex: Int, page: Int, namaBank: String, plafond: Rupiah?, outstanding: Rupiah?,
                pricing: Double?, kegunaan: String, jenisFasilitas: String, tanggalAkadTermuda: Date?,
                tanggalJatuhTempo: Date?, tenor: Int?, kolTerburuk: Int?, kolTerkini: Int?,
                flagRestrukturisasi: String, restrukturKe: Int?, jaminan: String? = nil, flags: [FlagReason] = []) {
        self.id = id; self.identityIndex = identityIndex; self.page = page; self.namaBank = namaBank
        self.plafond = plafond; self.outstanding = outstanding; self.pricing = pricing; self.kegunaan = kegunaan
        self.jenisFasilitas = jenisFasilitas; self.tanggalAkadTermuda = tanggalAkadTermuda
        self.tanggalJatuhTempo = tanggalJatuhTempo; self.tenor = tenor; self.kolTerburuk = kolTerburuk
        self.kolTerkini = kolTerkini; self.flagRestrukturisasi = flagRestrukturisasi; self.restrukturKe = restrukturKe
        self.jaminan = jaminan; self.flags = flags
    }

    /// Still counts as "Perlu dicek".
    public var isOpenFlag: Bool { !flags.isEmpty && !checked }
}

/// Total check: sum of active outstanding vs the iDeb's Ringkasan Fasilitas Baki Debet.
public struct CheckResult: Sendable, Hashable {
    public enum Status: Sendable, Hashable { case cocok, selisih, notAvailable }
    public var sumOutstanding: Rupiah
    public var iDebTotal: Rupiah?
    public var status: Status {
        guard let iDebTotal else { return .notAvailable }
        return sumOutstanding == iDebTotal ? .cocok : .selisih
    }
    /// Absolute difference (0 when not available).
    public var difference: Rupiah {
        guard let iDebTotal else { return 0 }
        let d = sumOutstanding - iDebTotal
        return d < 0 ? -d : d
    }
    /// Word used in the Excel check line ("Cocok", "Selisih", "-").
    public var excelWord: String {
        switch status { case .cocok: "Cocok"; case .selisih: "Selisih"; case .notAvailable: "-" }
    }
}

/// Summary tiles of one identity sheet.
public struct IdentitySummary: Sendable, Hashable {
    public var jumlahKreditur: Int
    public var totalOutstanding: Rupiah
    /// Worst Kol in the last 12 months (nil = "-").
    public var kolTerburuk: Int?
    public var restrukturisasi: Bool
    public var facilityCount: Int
}

/// The processed iDeb: everything the review screen and the Excel writer need.
public struct RekapDocument: Sendable, Hashable {
    public var debtorType: DebtorType
    /// Debtor name from the first "Nama" block (also used for the file name).
    public var debtorName: String
    public var identities: [Identity]
    public var pengurus: [Pengurus]
    /// Active facilities ("Fasilitas Aktif") in iDeb order, each assigned to one identity.
    public var facilities: [Facility]
    /// Ringkasan Fasilitas Baki Debet (nil when the iDeb has none).
    public var ringkasan: Rupiah?
    public var source: SourceInfo

    public init(debtorType: DebtorType, debtorName: String, identities: [Identity], pengurus: [Pengurus],
                facilities: [Facility], ringkasan: Rupiah?, source: SourceInfo) {
        self.debtorType = debtorType; self.debtorName = debtorName; self.identities = identities
        self.pengurus = pengurus; self.facilities = facilities; self.ringkasan = ringkasan; self.source = source
    }

    /// Facilities of one identity sheet, in iDeb order.
    public func facilities(of identity: Int) -> [Facility] { facilities.filter { $0.identityIndex == identity } }
    public var check: CheckResult { CheckEngine.check(self) }
    public func summary(of identity: Int) -> IdentitySummary { RulesEngine.summary(facilities(of: identity)) }
    /// Rows still flagged and not marked as checked.
    public var openFlagCount: Int { facilities.filter(\.isOpenFlag).count }
    public var editedCount: Int { facilities.filter { !$0.edited.isEmpty }.count }
    /// Display name of an identity sheet.
    public func name(of identity: Int) -> String {
        guard identities.indices.contains(identity), let n = identities[identity].nama, !n.isEmpty else { return debtorName }
        return n
    }
}

/// Progress of `SLIKEngine.process`.
public struct EngineProgress: Sendable, Hashable {
    public enum Step: Int, Sendable, Hashable, Comparable {
        case readingPDF = 0, readingFacilities, preparingPreview
        public static func < (a: Step, b: Step) -> Bool { a.rawValue < b.rawValue }
    }
    public var step: Step
    public var page: Int
    public var totalPages: Int
    public var fraction: Double {
        guard totalPages > 0 else { return 0 }
        // Reading the PDF is ~75 % of the time (PoC measurement); the rest is parsing and preparing.
        switch step {
        case .readingPDF: return 0.75 * Double(page) / Double(totalPages)
        case .readingFacilities: return 0.9
        case .preparingPreview: return 0.97
        }
    }
    public init(step: Step, page: Int, totalPages: Int) { self.step = step; self.page = page; self.totalPages = totalPages }
}

/// Cancel token checked between pages.
public final class CancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    public init() {}
    public func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    public var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}

/// Engine failures. Each maps to one message (M-901..M-905) or flow (mismatch, cancel).
public enum EngineError: Error, Sendable, Hashable {
    case noTextLayer                      // M-901
    case notIDeb                          // M-902
    case passwordProtected                // M-903
    case tooManyPages(Int)                // M-904
    case unknownLayout                    // M-905
    case typeMismatch(detected: DebtorType)
    case cancelled
    case readerCrashed
    case readerUnavailable                // PDFium not linked on this platform yet (iOS, backlog B-06)
    case fileTooLarge(Int)                // reported with M-904
    case writeVerificationFailed(String)  // read-back after writing did not match

    /// Message ID in the String Catalog, where one applies.
    public var messageID: String? {
        switch self {
        case .noTextLayer: "M-901"
        case .notIDeb, .readerUnavailable: "M-902"
        case .passwordProtected: "M-903"
        case .tooManyPages, .fileTooLarge: "M-904"
        case .unknownLayout: "M-905"
        case .typeMismatch, .cancelled, .readerCrashed, .writeVerificationFailed: nil
        }
    }

    /// Integer code used across the XPC boundary (0 = no error).
    public var code: Int {
        switch self {
        case .noTextLayer: 901
        case .notIDeb: 902
        case .passwordProtected: 903
        case .tooManyPages: 904
        case .unknownLayout: 905
        case .typeMismatch(let t): t == .individu ? 911 : 912
        case .cancelled: 920
        case .readerCrashed: 930
        case .readerUnavailable: 931
        case .fileTooLarge: 940
        case .writeVerificationFailed: 950
        }
    }

    public init?(code: Int, detail: Int = 0) {
        switch code {
        case 901: self = .noTextLayer
        case 902: self = .notIDeb
        case 903: self = .passwordProtected
        case 904: self = .tooManyPages(detail)
        case 905: self = .unknownLayout
        case 911: self = .typeMismatch(detected: .individu)
        case 912: self = .typeMismatch(detected: .badanUsaha)
        case 920: self = .cancelled
        case 930: self = .readerCrashed
        case 931: self = .readerUnavailable
        case 940: self = .fileTooLarge(detail)
        case 950: self = .writeVerificationFailed("")
        default: return nil
        }
    }
}

/// Limits enforced before and while reading.
public enum EngineLimits {
    public static let maxPages = 1_000
    /// 1,000 dense pages measured ~23 MB in the PoC; 200 MB leaves room without risking memory.
    public static let maxFileSize = 200 * 1024 * 1024
}
