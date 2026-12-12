// UserDefaults settings (language, appearance, default debtor type) and the recent-exports list
// (file names and dates only, clearable). The Settings window itself is milestone M4.
import Foundation
import Observation
import SLIKEngine

struct RecentExport: Codable, Hashable, Identifiable {
    var fileName: String
    var date: Date
    var debtorType: DebtorType
    /// Saved file location (shown with "Tampilkan di Finder"); not shown as text.
    var path: String?
    var id: String { fileName + "\(date.timeIntervalSince1970)" }
}

@MainActor
@Observable
final class SettingsStore {
    enum Appearance: String, CaseIterable { case system, light, dark }
    enum Language: String, CaseIterable { case system, id, en }

    @ObservationIgnored private let defaults: UserDefaults
    static let maxRecent = 10

    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Keys.appearance) } }
    var language: Language {
        didSet { defaults.set(language.rawValue, forKey: Keys.language); Self.apply(language) }
    }
    /// Points the catalog lookups at the chosen language (nil = device language).
    static func apply(_ l: Language) { AppLanguage.shared.code = l == .system ? nil : l.rawValue }
    var defaultDebtorType: DebtorType { didSet { defaults.set(defaultDebtorType.rawValue, forKey: Keys.debtorType) } }
    private(set) var recentExports: [RecentExport] = []

    private enum Keys {
        static let appearance = "appearance", language = "language", debtorType = "defaultDebtorType", recent = "recentExports"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = Appearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        let lang = Language(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .system
        language = lang
        Self.apply(lang)
        defaultDebtorType = DebtorType(rawValue: defaults.string(forKey: Keys.debtorType) ?? "") ?? .individu
        if let data = defaults.data(forKey: Keys.recent), let list = try? JSONDecoder().decode([RecentExport].self, from: data) {
            recentExports = list
        }
    }

    func addRecent(_ item: RecentExport) {
        recentExports.removeAll { $0.fileName == item.fileName }
        recentExports.insert(item, at: 0)
        if recentExports.count > Self.maxRecent { recentExports.removeLast(recentExports.count - Self.maxRecent) }
        saveRecent()
    }

    /// Removes one history entry; the exported file itself stays.
    func removeRecent(id: RecentExport.ID) {
        recentExports.removeAll { $0.id == id }
        saveRecent()
    }

    func clearRecent() {
        recentExports = []
        saveRecent()
    }

    private func saveRecent() {
        if let data = try? JSONEncoder().encode(recentExports) { defaults.set(data, forKey: Keys.recent) }
    }
}
