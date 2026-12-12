// Free Mac version: 7 completed exports per week, the week starting Monday 00:00 local time.
// The counter (count, week start, latest date seen) is a Keychain generic-password item, so it survives
// deleting and reinstalling the app (SR-MON-3). Setting the clock back keeps the count: the counter never
// returns to an earlier week (SR-MON-4). Only a completed export adds one (ExportService calls
// recordExport after the workbook was written, read back and saved). Paid = no limit.
import Foundation
import Observation
import Security

/// What the Keychain item holds.
struct WeeklyCounterState: Codable, Equatable {
    var count: Int
    var weekStart: Date
    var latestSeen: Date
}

/// Where the counter lives (Keychain in the app, in memory in tests).
protocol WeeklyCounterStorage: AnyObject {
    /// nil when there is no item yet; throws when the store cannot be read.
    func load() throws -> WeeklyCounterState?
    func save(_ state: WeeklyCounterState) throws
}

struct KeychainError: Error { var status: OSStatus }

/// Generic-password item in the login keychain (kept when the app is deleted).
final class KeychainCounterStorage: WeeklyCounterStorage {
    private let service: String
    private let account = "weekly-export-counter"

    init(service: String = "com.AhmadNizarHidayat.RekapSLIK.mac.weekly") { self.service = service }

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    func load() throws -> WeeklyCounterState? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data else { throw KeychainError(status: status) }
        return try JSONDecoder().decode(WeeklyCounterState.self, from: data)
    }

    func save(_ state: WeeklyCounterState) throws {
        let data = try JSONEncoder().encode(state)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrLabel as String] = "RekapSLIK weekly export counter"
            let s = SecItemAdd(add as CFDictionary, nil)
            guard s == errSecSuccess else { throw KeychainError(status: s) }
        } else if status != errSecSuccess {
            throw KeychainError(status: status)
        }
    }
}

@MainActor
@Observable
final class WeeklyLimitService: ExportQuotaProviding {
    /// Open point P8-1 (awaiting the owner's decision): when the Keychain cannot be read or written,
    /// the proposal is to allow the export and try the counter again next time. Set to false to block
    /// exports instead while the counter is unreadable.
    static let allowExportWhenCounterUnavailable = true

    @ObservationIgnored private let storage: WeeklyCounterStorage
    @ObservationIgnored private let purchase: any PurchaseProviding
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    let limit: Int

    private(set) var state: WeeklyCounterState
    /// True after the last read or write failed (P8-1).
    private(set) var counterUnavailable = false

    init(storage: WeeklyCounterStorage = KeychainCounterStorage(), purchase: any PurchaseProviding,
         limit: Int = AppConfig.weeklyLimit, now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.storage = storage
        self.purchase = purchase
        self.limit = limit
        self.now = now
        var cal = calendar
        cal.firstWeekday = 2   // weeks start on Monday
        self.calendar = cal
        let t = now()
        state = WeeklyCounterState(count: 0, weekStart: Self.weekStart(of: t, cal), latestSeen: t)
        refresh()
    }

    static func weekStart(of date: Date, _ cal: Calendar) -> Date {
        cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
    }

    private func nextMonday(after weekStart: Date) -> Date {
        calendar.date(byAdding: .weekOfYear, value: 1, to: weekStart) ?? weekStart.addingTimeInterval(7 * 86_400)
    }

    // MARK: ExportQuotaProviding

    var isLimited: Bool { !purchase.isPaid }
    var remaining: Int { max(0, limit - state.count) }
    var canExport: Bool {
        if purchase.isPaid { return true }
        if counterUnavailable { return Self.allowExportWhenCounterUnavailable }
        return remaining > 0
    }
    var nextReset: Date? { isLimited ? nextMonday(after: state.weekStart) : nil }

    /// Reads the counter and applies the week rules (TDD 5.3).
    func refresh() {
        let t = now()
        let stored: WeeklyCounterState?
        do {
            stored = try storage.load()
            counterUnavailable = false
        } catch {
            counterUnavailable = true
            PrivacyLog.failure("limit.read", code: Int((error as? KeychainError)?.status ?? -1))
            return
        }
        var s = stored ?? WeeklyCounterState(count: 0, weekStart: Self.weekStart(of: t, calendar), latestSeen: t)
        if t < s.latestSeen {
            // Clock moved back: keep the count and the week.
        } else if t >= nextMonday(after: s.weekStart) {
            s.count = 0
            s.weekStart = Self.weekStart(of: t, calendar)
        }
        s.latestSeen = max(s.latestSeen, t)
        if s != stored { write(s) }
        state = s
    }

    /// One completed export.
    func recordExport() {
        guard !purchase.isPaid else { return }
        refresh()
        guard !counterUnavailable else { return }
        var s = state
        s.count += 1
        if write(s) { state = s }
    }

    @discardableResult
    private func write(_ s: WeeklyCounterState) -> Bool {
        do {
            try storage.save(s)
            return true
        } catch {
            counterUnavailable = true
            PrivacyLog.failure("limit.write", code: Int((error as? KeychainError)?.status ?? -1))
            return false
        }
    }
}
