// Weekly limit (SR-MON-1..4, TDD 5.3, open point P8-1): reset at Monday 00:00 local time, clock moved
// back, only completed exports count, paid = no limit, Keychain error path, and the real Keychain item.
import XCTest
@testable import RekapSLIK_macOS

@MainActor
final class FakePurchase: PurchaseProviding {
    var isPaid = false
    var canPurchase: Bool { !isPaid }
    var displayPrice: String? { "Rp 79.000" }
    var purchaseDate: Date?
    func purchase() async -> PurchaseOutcome { isPaid = true; return .purchased }
    func restore() async -> Bool { isPaid }
}

final class MemoryCounterStorage: WeeklyCounterStorage {
    var state: WeeklyCounterState?
    var failReads = false
    var failWrites = false
    var writes = 0
    func load() throws -> WeeklyCounterState? {
        if failReads { throw KeychainError(status: errSecInteractionNotAllowed) }
        return state
    }
    func save(_ s: WeeklyCounterState) throws {
        if failWrites { throw KeychainError(status: errSecInteractionNotAllowed) }
        state = s; writes += 1
    }
}

@MainActor
final class WeeklyLimitTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Jakarta")!
        return c
    }()
    var clock = Date()
    let storage = MemoryCounterStorage()
    let purchase = FakePurchase()

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func makeService() -> WeeklyLimitService {
        WeeklyLimitService(storage: storage, purchase: purchase, now: { [unowned self] in self.clock }, calendar: cal)
    }

    func testSevenExportsThenBlocked() {
        clock = date(2026, 12, 9)   // Wednesday
        let s = makeService()
        XCTAssertEqual(s.remaining, 7)
        for _ in 0..<7 { XCTAssertTrue(s.canExport); s.recordExport() }
        XCTAssertEqual(s.remaining, 0)
        XCTAssertFalse(s.canExport)
        XCTAssertTrue(s.isLimited)
    }

    func testResetAtMondayMidnightLocalTime() {
        clock = date(2026, 12, 13, 23, 59)   // Sunday 23:59
        let s = makeService()
        for _ in 0..<7 { s.recordExport() }
        XCTAssertFalse(s.canExport)
        XCTAssertEqual(s.nextReset, date(2026, 12, 14, 0, 0))
        clock = date(2026, 12, 14, 0, 0)     // Monday 00:00
        s.refresh()
        XCTAssertEqual(s.remaining, 7)
        XCTAssertTrue(s.canExport)
        XCTAssertEqual(s.nextReset, date(2026, 12, 21, 0, 0))
    }

    func testMondayIsStillTheSameWeekUntilNextMonday() {
        clock = date(2026, 12, 14, 0, 1)
        let s = makeService()
        s.recordExport(); s.recordExport()
        clock = date(2026, 12, 20, 23, 59)
        s.refresh()
        XCTAssertEqual(s.remaining, 5)
    }

    func testClockMovedBackKeepsTheCount() {
        clock = date(2026, 12, 16)
        let s = makeService()
        for _ in 0..<7 { s.recordExport() }
        clock = date(2026, 12, 1)            // two weeks earlier
        s.refresh()
        XCTAssertEqual(s.remaining, 0, "setting the date back must not give new exports")
        XCTAssertFalse(s.canExport)
        clock = date(2026, 12, 21, 0, 0)     // the real next Monday
        s.refresh()
        XCTAssertEqual(s.remaining, 7)
    }

    func testCounterSurvivesANewServiceInstance() {
        clock = date(2026, 12, 9)
        let a = makeService()
        a.recordExport(); a.recordExport(); a.recordExport()
        let b = makeService()                // as after deleting and reinstalling the app
        XCTAssertEqual(b.remaining, 4)
    }

    func testOnlyRecordedExportsCount() {
        clock = date(2026, 12, 9)
        let s = makeService()
        s.refresh(); s.refresh()             // opening, failing, cancelling never call recordExport
        XCTAssertEqual(s.remaining, 7)
    }

    func testPaidHasNoLimit() {
        clock = date(2026, 12, 9)
        let s = makeService()
        for _ in 0..<7 { s.recordExport() }
        XCTAssertFalse(s.canExport)
        purchase.isPaid = true
        XCTAssertTrue(s.canExport)
        XCTAssertFalse(s.isLimited)
        XCTAssertNil(s.nextReset)
        let before = storage.writes
        s.recordExport()
        XCTAssertEqual(storage.writes, before, "paid exports are not counted")
    }

    func testKeychainReadErrorFollowsP8_1() {
        clock = date(2026, 12, 9)
        storage.state = WeeklyCounterState(count: 7, weekStart: WeeklyLimitService.weekStart(of: clock, { var c = cal; c.firstWeekday = 2; return c }()), latestSeen: clock)
        storage.failReads = true
        let s = makeService()
        XCTAssertTrue(s.counterUnavailable)
        XCTAssertEqual(s.canExport, WeeklyLimitService.allowExportWhenCounterUnavailable)
        storage.failReads = false            // "retry next time"
        s.refresh()
        XCTAssertFalse(s.counterUnavailable)
        XCTAssertFalse(s.canExport)
    }

    func testKeychainWriteErrorFollowsP8_1() {
        clock = date(2026, 12, 9)
        let s = makeService()
        storage.failWrites = true
        s.recordExport()
        XCTAssertTrue(s.counterUnavailable)
        XCTAssertEqual(s.canExport, WeeklyLimitService.allowExportWhenCounterUnavailable)
    }

    /// The real Keychain item (a test-only service name, removed afterwards).
    func testKeychainStorageRoundTrip() throws {
        let service = "com.AhmadNizarHidayat.RekapSLIK.mac.weekly.tests"
        let k = KeychainCounterStorage(service: service)
        defer {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
        }
        let s = WeeklyCounterState(count: 3, weekStart: date(2026, 12, 7, 0, 0), latestSeen: date(2026, 12, 9))
        do {
            try k.save(s)
        } catch let e as KeychainError {
            throw XCTSkip("Keychain not available to this test host (status \(e.status))")
        }
        XCTAssertEqual(try k.load(), s)
        var t = s; t.count = 4
        try k.save(t)
        XCTAssertEqual(try k.load(), t)
    }
}
