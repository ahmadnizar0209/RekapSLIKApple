// Purchase (StoreKitTest: buy, restore, refund) and export (file-name rule, no silent overwrite,
// save-failure messages, recent list and counter update only after a completed export).
import XCTest
import StoreKit
import StoreKitTest
import SLIKEngine
@testable import RekapSLIK_macOS

/// Writes into a temporary folder, or fails on purpose.
@MainActor
final class TempPlatform: PlatformServices {
    let folder: URL
    var failure: SaveFailure?
    init() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("RekapSLIKTests-\(UUID().uuidString)", isDirectory: true)
    }
    func makeTextSource() -> any PDFTextSource { InProcessPDFTextSource() }
    var saveFolderDisplayName: String { "Tes" }
    func save(_ data: Data, fileName: String) throws(SaveFailure) -> URL {
        if let failure { throw failure }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = ExportService.uniqueURL(in: folder, fileName: fileName)
        do { try data.write(to: url, options: .withoutOverwriting) } catch { throw .other("Tes") }
        return url
    }
    func chooseSaveFolder() async -> Bool { false }
    func openInSpreadsheet(_ url: URL) {}
    func showInFileBrowser(_ url: URL) {}
    func share(_ url: URL, completion: @escaping @MainActor () -> Void) { completion() }
    func openAppStore() {}
    func quit() {}
}

@MainActor
final class CountingQuota: ExportQuotaProviding {
    var recorded = 0
    var isLimited: Bool { true }
    var remaining: Int { 7 - recorded }
    var canExport: Bool { remaining > 0 }
    var nextReset: Date? { nil }
    func refresh() {}
    func recordExport() { recorded += 1 }
}

@MainActor
final class StoreAndExportTests: XCTestCase {

    // MARK: fictitious document (no real iDeb data)

    func document(name: String = "BUDI SANTOSO") -> RekapDocument {
        var id = Identity()
        id.nama = name; id.nik = "3200000000000001"; id.alamats = ["JL CONTOH NO 1, KOTA FIKTIF"]
        let f = Facility(id: 0, identityIndex: 0, page: 3, namaBank: "Bank Contoh", plafond: 100_000_000, outstanding: 50_000_000,
                         pricing: 0.11, kegunaan: "Modal Kerja", jenisFasilitas: "Kredit", tanggalAkadTermuda: nil,
                         tanggalJatuhTempo: nil, tenor: 36, kolTerburuk: 1, kolTerkini: 1, flagRestrukturisasi: "Tidak",
                         restrukturKe: nil, jaminan: nil)
        return RekapDocument(debtorType: .individu, debtorName: name, identities: [id], pengurus: [], facilities: [f],
                             ringkasan: 50_000_000, source: SourceInfo(fileName: "iDeb_contoh.pdf", pageCount: 5, fileSize: 1000, format: .a4))
    }

    func makeSettings() -> SettingsStore {
        let suite = "RekapSLIKTests-\(UUID().uuidString)"
        return SettingsStore(defaults: UserDefaults(suiteName: suite)!)
    }

    // MARK: file names

    func testFileNameRule() {
        let day = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 12))!
        XCTAssertEqual(ExportService.fileName(for: document(), date: day), "RekapSLIK_BUDI_SANTOSO_2026-12-12.xlsx")
        XCTAssertEqual(ExportService.fileName(for: document(name: "PT. MAJU/JAYA, Tbk"), date: day), "RekapSLIK_PT_MAJU_JAYA_Tbk_2026-12-12.xlsx")
        XCTAssertEqual(ExportService.fileName(for: document(name: ""), date: day), "RekapSLIK_iDeb_contoh_2026-12-12.xlsx")
    }

    func testNoSilentOverwrite() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("RekapSLIKTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let a = ExportService.uniqueURL(in: folder, fileName: "R.xlsx")
        try Data([1]).write(to: a)
        let b = ExportService.uniqueURL(in: folder, fileName: "R.xlsx")
        try Data([2]).write(to: b)
        let c = ExportService.uniqueURL(in: folder, fileName: "R.xlsx")
        XCTAssertEqual([a, b, c].map(\.lastPathComponent), ["R.xlsx", "R (2).xlsx", "R (3).xlsx"])
        XCTAssertEqual(try Data(contentsOf: a), Data([1]), "the first file is untouched")
    }

    // MARK: export flow

    func testCompletedExportUpdatesCounterAndRecentList() async throws {
        let platform = TempPlatform(), quota = CountingQuota(), settings = makeSettings()
        defer { try? FileManager.default.removeItem(at: platform.folder) }
        let service = ExportService(platform: platform, quota: quota, settings: settings, session: SessionStore())
        let outcome = try await service.export(document())
        XCTAssertTrue(FileManager.default.fileExists(atPath: outcome.url.path))
        XCTAssertEqual(quota.recorded, 1)
        XCTAssertEqual(settings.recentExports.first?.fileName, outcome.fileName)
        let second = try await service.export(document())
        XCTAssertNotEqual(second.url, outcome.url, "a second export never replaces the first")
        XCTAssertEqual(quota.recorded, 2)
        XCTAssertEqual(settings.recentExports.count, 2)
        settings.clearRecent()
        XCTAssertTrue(settings.recentExports.isEmpty)
    }

    func testRemoveOneRecentExportKeepsTheOthers() {
        let s = makeSettings()
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        let a = RecentExport(fileName: "RekapSLIK_A.xlsx", date: day, debtorType: .individu, path: nil)
        let b = RecentExport(fileName: "RekapSLIK_B.xlsx", date: day, debtorType: .badanUsaha, path: nil)
        s.addRecent(a); s.addRecent(b)
        s.removeRecent(id: a.id)
        XCTAssertEqual(s.recentExports.map(\.fileName), ["RekapSLIK_B.xlsx"])
        s.clearRecent()
        XCTAssertTrue(s.recentExports.isEmpty)
    }

    func testLanguageAndAppearanceAreSavedAndApplied() {
        let suite = "RekapSLIKTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let s = SettingsStore(defaults: defaults)
        XCTAssertEqual(s.language, .system)
        XCTAssertNil(AppLanguage.shared.code)

        s.language = .en; s.appearance = .dark
        XCTAssertEqual(AppLanguage.shared.code, "en")
        XCTAssertEqual(Messages.t("X-080"), "Settings")
        s.language = .id
        XCTAssertEqual(Messages.t("X-080"), "Pengaturan")

        // A new launch reads both back.
        let again = SettingsStore(defaults: defaults)
        XCTAssertEqual(again.language, .id)
        XCTAssertEqual(again.appearance, .dark)

        again.language = .system
        XCTAssertNil(AppLanguage.shared.code)
    }

    func testFailedSaveCountsNothing() async {
        let platform = TempPlatform(), quota = CountingQuota(), settings = makeSettings()
        platform.failure = .diskFull("Dokumen")
        let service = ExportService(platform: platform, quota: quota, settings: settings, session: SessionStore())
        do {
            _ = try await service.export(document())
            XCTFail("expected a save failure")
        } catch {
            XCTAssertEqual(error, .diskFull("Dokumen"))
        }
        XCTAssertEqual(quota.recorded, 0)
        XCTAssertTrue(settings.recentExports.isEmpty)
    }

    func testSaveFailureMessages() {
        XCTAssertTrue(Messages.saveFailedBody(.diskFull("Dokumen")).contains("Dokumen"))
        XCTAssertTrue(Messages.saveFailedBody(.permission("Unduhan")).contains("Unduhan"))
        XCTAssertNotEqual(Messages.saveFailedBody(.diskFull("A")), Messages.saveFailedBody(.permission("A")))
        XCTAssertFalse(Messages.saveFailedBody(.verification).isEmpty)
        XCTAssertNotEqual(Messages.t("M-520"), "M-520", "the catalog is bundled")
    }

    // MARK: StoreKit (local test session with Shared/Resources/RekapSLIK.storekit)

    func makeSession() throws -> SKTestSession {
        let session = try SKTestSession(configurationFileNamed: "RekapSLIK")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.askToBuyEnabled = false
        return session
    }

    /// On this Mac the hosted test bundle's SKTestSession does not reach the StoreKit environment the
    /// host app uses (a purchase never shows in session.allTransactions and clearTransactions leaves an
    /// earlier test purchase in place). Tests that need a clean store skip in that case; the purchase,
    /// restore and refund flow is then checked by hand in the app with the scheme's StoreKit file.
    func requireControllableStore(_ session: SKTestSession) async throws {
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.revocationDate == nil, session.allTransactions().isEmpty {
                throw XCTSkip("SKTestSession does not control the host app's StoreKit store (leftover \(t.productID))")
            }
        }
    }

    func testProductsLoad() async throws {
        _ = try makeSession()
        let mac = EntitlementService(productID: AppConfig.macProductID)
        await mac.loadProduct()
        XCTAssertNotNil(mac.product)
        XCTAssertTrue(mac.canPurchase)
        let ios = EntitlementService(productID: AppConfig.iOSProductID)
        await ios.loadProduct()
        XCTAssertNotNil(ios.product)
    }

    func testPurchaseRestoreAndRefund() async throws {
        let session = try makeSession()
        try await requireControllableStore(session)
        let store = EntitlementService(productID: AppConfig.macProductID)
        await store.start()
        XCTAssertFalse(store.isPaid)

        let outcome = await store.purchase()
        XCTAssertEqual(outcome, .purchased)
        XCTAssertTrue(store.isPaid)
        XCTAssertNotNil(store.purchaseDate)
        XCTAssertFalse(store.canPurchase)

        // A new install: a fresh service finds the purchase among the current entitlements.
        let fresh = EntitlementService(productID: AppConfig.macProductID)
        await fresh.refresh()
        XCTAssertTrue(fresh.isPaid)

        // Refund turns paid off.
        let tx = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == AppConfig.macProductID })
        try session.refundTransaction(identifier: UInt(tx.identifier))
        await fresh.refresh()
        XCTAssertFalse(fresh.isPaid)
        session.clearTransactions()
    }

    func testRestoreWithNoPurchase() async throws {
        try await requireControllableStore(try makeSession())
        let store = EntitlementService(productID: AppConfig.macProductID)
        await store.refresh()
        XCTAssertFalse(store.isPaid)
    }

    func testFailedPurchaseChangesNothing() async throws {
        let session = try makeSession()
        try await requireControllableStore(session)
        session.failTransactionsEnabled = true
        let store = EntitlementService(productID: AppConfig.macProductID)
        await store.loadProduct()
        let outcome = await store.purchase()
        XCTAssertEqual(outcome, .failed)
        XCTAssertFalse(store.isPaid)
        session.failTransactionsEnabled = false
    }

    func testPaidRemovesTheWeeklyLimit() async throws {
        try await requireControllableStore(try makeSession())
        let store = EntitlementService(productID: AppConfig.macProductID)
        await store.start()
        let storage = MemoryCounterStorage()
        let limit = WeeklyLimitService(storage: storage, purchase: store)
        for _ in 0..<7 { limit.recordExport() }
        XCTAssertFalse(limit.canExport)
        _ = await store.purchase()
        XCTAssertTrue(limit.canExport)
        XCTAssertFalse(limit.isLimited)
    }
}
