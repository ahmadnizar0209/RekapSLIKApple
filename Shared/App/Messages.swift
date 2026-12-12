// Typed access to the String Catalog (Shared/Resources/Localizable.xcstrings: Indonesian base, English
// second) and the mapping of engine, save and purchase errors to message IDs. Every UI string comes
// from here: the keys are the message IDs of the approved message table (M-xxx); X-xxx keys are UI
// labels the table does not list (tile captions, table headers, accessibility labels).
//
// Pairs written "A / B" in the table (M-213, M-306, M-407, M-503, M-523), "title · subtitle" pairs
// (M-104, M-105, M-107, M-312) and "title — body" errors (M-901..M-905) are one catalog entry each and
// are split here, so translators see the whole message.
import Foundation
import Observation
import SLIKEngine

/// The app language chosen in Settings (nil = follow the device). Observable, so every view whose body
/// reads a catalog string redraws when the language changes: no restart needed.
@Observable
final class AppLanguage: @unchecked Sendable {
    static let shared = AppLanguage()
    /// "id" or "en"; nil follows the device language.
    var code: String?

    /// Language in use now: the chosen one, else the device's first supported one (Indonesian base).
    var effectiveCode: String {
        if let code { return code }
        let preferred = Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "id"
        return preferred.hasPrefix("en") ? "en" : "id"
    }
    var locale: Locale { code == nil ? .current : Locale(identifier: effectiveCode == "en" ? "en_US" : "id_ID") }
    var bundle: Bundle {
        guard let code, let path = Bundle.main.path(forResource: code, ofType: "lproj"), let b = Bundle(path: path) else { return .main }
        return b
    }
}

enum Messages {
    /// Catalog string for a message ID, in the language chosen in Settings.
    static func t(_ id: String) -> String {
        let lang = AppLanguage.shared
        if lang.code == nil { return String(localized: String.LocalizationValue(id), table: "Localizable", bundle: .main) }
        return lang.bundle.localizedString(forKey: id, value: nil, table: "Localizable")
    }
    /// Catalog string with format arguments (%lld, %@, positional %1$lld …).
    static func f(_ id: String, _ args: CVarArg...) -> String {
        String(format: t(id), locale: AppLanguage.shared.locale, arguments: args)
    }

    /// Part `index` of an "A / B" pair.
    static func pair(_ id: String, _ index: Int) -> String { part(t(id), " / ", index) }
    /// Part `index` of an "A / B" pair, then formatted with `args`.
    static func pairF(_ id: String, _ index: Int, _ args: CVarArg...) -> String {
        String(format: pair(id, index), locale: AppLanguage.shared.locale, arguments: args)
    }
    /// Part `index` of a "title · subtitle" entry.
    static func dot(_ id: String, _ index: Int) -> String { part(t(id), " · ", index) }

    static func part(_ s: String, _ sep: String, _ index: Int) -> String {
        let parts = s.components(separatedBy: sep)
        return parts.indices.contains(index) ? parts[index] : s
    }

    // MARK: debtor type

    static func typeName(_ t: DebtorType) -> String { dot(t == .individu ? "M-104" : "M-105", 0) }

    // MARK: errors

    /// Title and body of an error card or pop-up.
    struct ErrorText: Equatable {
        var title: String
        var body: String
        var countsNote: String = Messages.t("M-906")
    }

    static func titleBody(_ id: String) -> ErrorText {
        let s = t(id)
        let parts = s.components(separatedBy: " — ")
        return ErrorText(title: parts.first ?? s, body: parts.dropFirst().joined(separator: " — "))
    }

    /// Message for an engine failure shown on the start screen (nil for flows: mismatch, cancel).
    static func error(_ e: EngineError) -> ErrorText? {
        switch e {
        case .typeMismatch, .cancelled: return nil
        case .readerCrashed: return titleBody("X-070")
        case .writeVerificationFailed: return titleBody("X-071")
        default: return e.messageID.map(titleBody)
        }
    }

    /// Body of the type-mismatch pop-up: the file's type is `detected`.
    static func mismatchBody(detected: DebtorType) -> String { t(detected == .badanUsaha ? "M-211" : "M-212") }
    /// "Ganti ke …" button for the detected type.
    static func switchButton(to detected: DebtorType) -> String { pair("M-213", detected == .badanUsaha ? 0 : 1) }

    /// Body of the save-failed pop-up (M-520 title).
    static func saveFailedBody(_ failure: SaveFailure) -> String {
        switch failure {
        case .diskFull(let folder): return f("M-521", folder)
        case .permission(let folder): return f("M-522", folder)
        case .verification: return titleBody("X-071").body
        case .other(let folder): return f("X-072", folder)
        }
    }

    // MARK: platform variants and purchase

    /// "Tampilkan di Finder" (macOS) / "Tampilkan di File" (iOS).
    static var showInFiles: String {
        #if os(macOS)
        t("M-513")
        #else
        t("M-513.ios")
        #endif
    }

    /// What the purchase unlocks: M-603 (macOS, no weekly limit) or M-704 (iOS, no ads).
    static var purchaseBenefits: [String] {
        #if os(macOS)
        t("M-603").components(separatedBy: " · ")
        #else
        t("M-704").components(separatedBy: " · ")
        #endif
    }

    /// Days, hours and minutes from `now` until `date` (never negative), for M-604.
    static func countdown(to date: Date, from now: Date = Date()) -> (days: Int, hours: Int, minutes: Int) {
        let total = max(0, Int(date.timeIntervalSince(now)) / 60)
        return (total / 1440, (total % 1440) / 60, total % 60)
    }

    // MARK: numbers

    static let rupiahLocale = Locale(identifier: "id_ID")

    /// "500.000.000" (iDeb style grouping, no decimals shown when whole).
    static func amount(_ v: Rupiah?) -> String {
        guard let v else { return "" }
        let n = NSDecimalNumber(decimal: v)
        let f = NumberFormatter()
        f.locale = rupiahLocale; f.numberStyle = .decimal
        f.minimumFractionDigits = 0; f.maximumFractionDigits = 2
        return f.string(from: n) ?? n.stringValue
    }

    /// "Rp 845,9 jt" for summary tiles.
    static func shortRupiah(_ v: Rupiah) -> String {
        let d = NSDecimalNumber(decimal: v).doubleValue
        let (div, unit): (Double, String?) = abs(d) >= 1e12 ? (1e12, t("X-092")) : abs(d) >= 1e9 ? (1e9, t("X-091")) : abs(d) >= 1e6 ? (1e6, t("X-090")) : (1, nil)
        let f = NumberFormatter()
        f.locale = AppLanguage.shared.effectiveCode == "en" ? Locale(identifier: "en_US") : rupiahLocale
        f.numberStyle = .decimal; f.maximumFractionDigits = unit == nil ? 0 : 1
        let s = f.string(from: NSNumber(value: d / div)) ?? "\(d / div)"
        return "Rp " + s + (unit.map { " " + $0 } ?? "")
    }

    static func percent(_ v: Double?) -> String {
        guard let v else { return "" }
        let f = NumberFormatter()
        f.locale = rupiahLocale; f.numberStyle = .decimal; f.minimumFractionDigits = 2; f.maximumFractionDigits = 4
        return (f.string(from: NSNumber(value: v * 100)) ?? "\(v * 100)") + "%"
    }

    static func date(_ d: Date?) -> String { d.map(ValueParsers.formString) ?? "" }

    static func fileSize(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

/// Why a save failed (pop-up M-520..M-522). The export is not counted in every case.
enum SaveFailure: Error, Equatable {
    case diskFull(String)
    case permission(String)
    case verification
    case other(String)
}
