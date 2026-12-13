// Dependency wiring per platform: the engine's PDF source and the platform services, the app-wide
// stores and view models, AppConfig constants (product and AdMob IDs), the weekly-limit and purchase
// protocols, and the privacy-safe logger that never logs iDeb values.
import Foundation
import Observation
import os
import SLIKEngine

// MARK: - Constants

enum AppConfig {
    static let appName = "RekapSLIK"
    /// Free exports per week on the macOS free version (WeeklyLimitService).
    static let weeklyLimit = 7

    /// One-time purchase (non-consumable, Rp 79.000), one product per platform. The owner creates
    /// both in App Store Connect; Shared/Resources/RekapSLIK.storekit holds them for local tests.
    static let iOSProductID = "com.AhmadNizarHidayat.RekapSLIK.unlock"
    static let macProductID = "com.AhmadNizarHidayat.RekapSLIK.mac.unlock"
    #if os(macOS)
    static let productID = macProductID
    /// App Store page (search link until the app has an ID).
    static let appStoreURL = URL(string: "macappstore://apps.apple.com/search?term=RekapSLIK")!
    #else
    static let productID = iOSProductID
    static let appStoreURL = URL(string: "itms-apps://apps.apple.com/search?term=RekapSLIK")!
    #endif

    /// Public support and privacy pages (GitHub Pages, repo ahmadnizar0209/rekapslik-support); the same
    /// URLs go into App Store Connect.
    static let supportURL = URL(string: "https://ahmadnizar0209.github.io/rekapslik-support/")!
    static let privacyPolicyURL = URL(string: "https://ahmadnizar0209.github.io/rekapslik-support/privacy.html")!

    // AdMob (iOS free version only). The app ID must also be in the iOS Info.plist as
    // GADApplicationIdentifier (RekapSLIK-iOS/Info.plist); it is read back from there.
    static let adMobAppID = "ca-app-pub-6450219017640890~4518991516"
    /// Real banner unit, used only by Release builds on a device.
    static let adMobBannerUnitID = "ca-app-pub-6450219017640890/9582122646"
    /// Google's official test banner unit (adaptive banner), used by Debug builds and the simulator
    /// so the owner's AdMob account never receives test traffic.
    static let adMobTestBannerUnitID = "ca-app-pub-3940256099942544/2435281174"
    static var bannerUnitID: String {
        #if DEBUG || targetEnvironment(simulator)
        return adMobTestBannerUnitID
        #else
        return adMobBannerUnitID
        #endif
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0" }
}

// MARK: - Platform hooks

/// What differs per platform (macOS: XPC reader, Finder; iOS: in-process reader, Files).
@MainActor
protocol PlatformServices: AnyObject {
    /// A fresh PDF source for one document.
    func makeTextSource() -> any PDFTextSource
    /// Folder name shown in "Dokumen › RekapSLIK" style.
    var saveFolderDisplayName: String { get }
    /// Writes the workbook in the save folder under `fileName`, never overwriting: a taken name gets " (2)", " (3)" …
    func save(_ data: Data, fileName: String) throws(SaveFailure) -> URL
    /// Lets the user choose another save folder. Returns false when cancelled (or not offered).
    func chooseSaveFolder() async -> Bool
    func openInSpreadsheet(_ url: URL)
    func showInFileBrowser(_ url: URL)
    /// The system share sheet for the file; `completion` runs once it closes (shared or cancelled).
    func share(_ url: URL, completion: @escaping @MainActor () -> Void)
    func openAppStore()
    /// Ends the app after the discard pop-up allowed it (macOS only).
    func quit()
}

/// Weekly export limit. macOS free version: WeeklyLimitService (Keychain). iOS: no limit.
@MainActor
protocol ExportQuotaProviding: AnyObject {
    /// False when there is no weekly limit (iOS, or the paid Mac version).
    var isLimited: Bool { get }
    var remaining: Int { get }
    /// True when an export may start now.
    var canExport: Bool { get }
    /// Next Monday 00:00 local time (nil when not limited).
    var nextReset: Date? { get }
    /// Re-reads the counter (week change, purchase).
    func refresh()
    /// Called once per completed export (written, read back and saved).
    func recordExport()
}

/// iOS / iPadOS: no weekly limit (the free version shows ads instead).
final class UnlimitedExportQuota: ExportQuotaProviding {
    var isLimited: Bool { false }
    var remaining: Int { AppConfig.weeklyLimit }
    var canExport: Bool { true }
    var nextReset: Date? { nil }
    func refresh() {}
    func recordExport() {}
}

enum PurchaseOutcome: Equatable { case purchased, cancelled, pending, failed }

/// One-time purchase (EntitlementService, StoreKit 2).
@MainActor
protocol PurchaseProviding: AnyObject {
    var isPaid: Bool { get }
    /// True when the product loaded and is not bought yet.
    var canPurchase: Bool { get }
    /// Store price ("Rp 79.000"), nil until the product loaded.
    var displayPrice: String? { get }
    var purchaseDate: Date? { get }
    func purchase() async -> PurchaseOutcome
    /// "Pulihkan pembelian": returns true when a purchase was found.
    func restore() async -> Bool
}

// MARK: - Logger

/// Logs event names only: never file names, debtor names, amounts or any other iDeb value.
enum PrivacyLog {
    private static let logger = Logger(subsystem: "com.AhmadNizarHidayat.RekapSLIK", category: "app")
    static func event(_ name: StaticString) {
        logger.info("\(name, privacy: .public)")
    }
    static func failure(_ name: StaticString, code: Int) {
        logger.error("\(name, privacy: .public) code=\(code, privacy: .public)")
    }
}

// MARK: - Wiring

@MainActor
@Observable
final class AppEnvironment {
    @ObservationIgnored let platform: any PlatformServices
    @ObservationIgnored let quota: any ExportQuotaProviding
    @ObservationIgnored let purchase: any PurchaseProviding
    let router = AppRouter()
    let session = SessionStore()
    let settings: SettingsStore
    @ObservationIgnored private(set) var exportService: ExportService!
    @ObservationIgnored private(set) var start: StartViewModel!
    @ObservationIgnored private(set) var processing: ProcessingViewModel!
    @ObservationIgnored private(set) var review: ReviewViewModel!
    @ObservationIgnored private(set) var export: ExportViewModel!
    @ObservationIgnored private(set) var settingsModel: SettingsViewModel!
    /// Set when the weekly-limit panel stopped an export: "Lanjutkan ekspor" continues it after a purchase.
    var exportWaitingForPurchase = false

    init(platform: any PlatformServices, quota: any ExportQuotaProviding,
         purchase: any PurchaseProviding, settings: SettingsStore = SettingsStore()) {
        self.platform = platform
        self.quota = quota
        self.purchase = purchase
        self.settings = settings
        exportService = ExportService(platform: platform, quota: quota, settings: settings, session: session)
        start = StartViewModel(env: self)
        processing = ProcessingViewModel(env: self)
        review = ReviewViewModel(env: self)
        export = ExportViewModel(env: self)
        settingsModel = SettingsViewModel(env: self)
    }

    /// Engine for a new document, reading through the platform's PDF source.
    func makeEngine() -> SLIKEngine { SLIKEngine(source: platform.makeTextSource()) }

    // MARK: leaving a document ("Hapus rekap ini?")

    /// Runs `intent` now, or first asks with the discard pop-up when the summary is not exported.
    func leaveDocument(_ intent: DiscardIntent) {
        if session.needsDiscardPrompt {
            router.present(.discard(name: session.document.map { $0.debtorName } ?? "", intent: intent))
        } else {
            perform(intent)
        }
    }

    /// Continues after the document was exported or discarded.
    func perform(_ intent: DiscardIntent) {
        session.clear()
        review.reset()
        export.reset()
        router.screen = .start
        switch intent {
        case .home: break
        case .openFile(let url): if let url { start.open(url) } else { start.showImporter = true }
        case .quit: platform.quit()
        }
    }

    /// "Ekspor kemudian hapus": export, then continue only if the export succeeded.
    func exportThenLeave(_ intent: DiscardIntent) {
        export.perform(force: true) { [weak self] ok in
            guard ok, let self else { return }
            self.export.result = nil
            self.perform(intent)
        }
    }
}

/// What the user wanted to do when the discard pop-up appeared.
enum DiscardIntent: Equatable {
    case home
    case openFile(URL?)
    case quit
}
