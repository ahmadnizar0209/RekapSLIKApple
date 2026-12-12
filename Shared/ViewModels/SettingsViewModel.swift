// State for the revised Settings (tabs Umum / Lisensi / Riwayat / Tentang): language, appearance, save
// folder, recent-exports history, buy / restore with the thank-you and failure pop-ups, and the
// weekly-limit countdown. The Settings window (Mac / iPad) and the iPhone settings screen are M4; in M3
// the limit panel (Mac) and the placeholder settings sheet (iPhone) call Buy and Restore from here.
import Foundation
import Observation
import SLIKEngine

@MainActor
@Observable
final class SettingsViewModel {
    @ObservationIgnored unowned let env: AppEnvironment

    enum Tab: CaseIterable { case umum, lisensi, riwayat, tentang }
    var tab: Tab = .umum
    /// iPhone / iPad settings sheet.
    var isPresented = false
    private(set) var isPurchasing = false
    private(set) var isRestoring = false

    init(env: AppEnvironment) { self.env = env }

    // MARK: Umum

    var appearance: SettingsStore.Appearance {
        get { env.settings.appearance }
        set { env.settings.appearance = newValue }
    }
    var language: SettingsStore.Language {
        get { env.settings.language }
        set { env.settings.language = newValue }
    }
    var saveFolderName: String { env.platform.saveFolderDisplayName }
    func chooseSaveFolder() { Task { _ = await env.platform.chooseSaveFolder() } }

    // MARK: Riwayat

    var recentExports: [RecentExport] { env.settings.recentExports }
    func clearHistory() { env.settings.clearRecent() }

    /// "Hapus iklan Rp 79.000" (iOS) / "Beli Rp 79.000" (macOS).
    var buyButtonTitle: String {
        #if os(macOS)
        Messages.pairF("M-1008", 1, priceText)
        #else
        Messages.pairF("M-1008", 0, priceText)
        #endif
    }

    // MARK: Lisensi

    var isPaid: Bool { env.purchase.isPaid }
    var canPurchase: Bool { env.purchase.canPurchase }
    /// "Rp 79.000" from the store, or the table's price before the product loaded.
    var priceText: String { env.purchase.displayPrice ?? Messages.t("X-110") }

    /// macOS M-1006 ("Gratis · {n}/7 tersisa" / "Berbayar · Tanpa batas"); iOS M-1007 ("Dengan iklan" / "Tanpa iklan").
    var statusText: String {
        #if os(macOS)
        isPaid ? Messages.pair("M-1006", 1) : Messages.pairF("M-1006", 0, env.quota.remaining)
        #else
        isPaid ? Messages.pairF("M-1007", 1, Messages.date(env.purchase.purchaseDate)) : Messages.pair("M-1007", 0)
        #endif
    }

    /// "Beli RekapSLIK" / "Hapus iklan": thank-you on success, M-710 when cancelled or failed.
    func buy() {
        guard !isPurchasing else { return }
        isPurchasing = true
        Task {
            let outcome = await env.purchase.purchase()
            isPurchasing = false
            if env.router.dialog == .weeklyLimit { env.router.dismissDialog() }
            switch outcome {
            case .purchased:
                env.quota.refresh()
                env.router.present(.thanks)
            case .cancelled, .failed:
                env.router.present(.purchaseFailed)
            case .pending:
                break
            }
        }
    }

    /// "Pulihkan pembelian": M-713 when found, M-714 when not.
    func restore() {
        guard !isRestoring else { return }
        isRestoring = true
        Task {
            let found = await env.purchase.restore()
            isRestoring = false
            env.quota.refresh()
            if found {
                env.exportWaitingForPurchase = false
                if env.router.dialog == .weeklyLimit { env.router.dismissDialog() }
            }
            env.router.present(.restoreResult(found: found))
        }
    }

    /// Thank-you button: "Lanjutkan ekspor" when an export was stopped by the limit (macOS), else "Selesai".
    var thanksButtonTitle: String {
        #if os(macOS)
        env.exportWaitingForPurchase ? Messages.pair("M-703", 0) : Messages.t("M-515")
        #else
        Messages.pair("M-703", 1)
        #endif
    }

    func closeThanks() {
        env.router.dismissDialog()
        if env.exportWaitingForPurchase {
            env.exportWaitingForPurchase = false
            env.export.request()
        }
    }

    /// "Nanti saja": back to the review; reading and preview stay available.
    func notNow() {
        env.exportWaitingForPurchase = false
        env.router.dismissDialog()
    }

    // MARK: weekly limit (macOS free)

    /// Days, hours and minutes until the counter resets (Monday 00:00 local time).
    func countdown(now: Date = Date()) -> (days: Int, hours: Int, minutes: Int) {
        guard let reset = env.quota.nextReset else { return (0, 0, 0) }
        return Messages.countdown(to: reset, from: now)
    }

    /// M-1005: "{n} ekspor gratis tersisa minggu ini. Direset Senin, {tanggal} pukul 00.00."
    var resetText: String {
        guard let reset = env.quota.nextReset else { return "" }
        let f = DateFormatter()
        f.locale = AppLanguage.shared.locale; f.setLocalizedDateFormatFromTemplate("d MMMM")
        return Messages.f("M-1005", env.quota.remaining, f.string(from: reset))
    }

    // MARK: Tentang

    var versionText: String { Messages.f("M-1010", AppConfig.version) }
    /// "Versi 1.0 (1)".
    var versionLine: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return Messages.f("X-161", "\(AppConfig.version) (\(build))")
    }

    // MARK: Settings screen texts (Screen 5, revised)

    /// Sidebar footer (Mac / iPad) and iPhone header line.
    var shortStatusText: String {
        #if os(macOS)
        isPaid ? Messages.pair("M-1006", 1) : Messages.f("X-158", env.quota.remaining)
        #else
        Messages.t(isPaid ? "X-160" : "X-159")
        #endif
    }
    /// Lisensi > Status line.
    var licenceDetail: String {
        #if os(macOS)
        isPaid ? Messages.pair("M-1006", 1) : Messages.f("X-158", env.quota.remaining) + " · " + Messages.t("X-155")
        #else
        statusText
        #endif
    }
    var buyRowTitle: String {
        #if os(macOS)
        Messages.t("X-144")
        #else
        Messages.t("X-152")
        #endif
    }
    var buyRowDetail: String {
        #if os(macOS)
        Messages.t("X-145")
        #else
        Messages.f("X-153", priceText)
        #endif
    }
}
