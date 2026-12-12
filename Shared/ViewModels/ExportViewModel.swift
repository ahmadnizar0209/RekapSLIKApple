// Export: flag-count confirmation, the export itself, the result card data (file, tiles, quota) and
// the Open / Show / Share actions.
import Foundation
import Observation
import SLIKEngine

@MainActor
@Observable
final class ExportViewModel {
    @ObservationIgnored unowned let env: AppEnvironment

    /// Result card over the review screen (Screen 4 option A).
    var result: ExportOutcome?
    private(set) var isExporting = false
    @ObservationIgnored private var afterExport: ((Bool) -> Void)?

    init(env: AppEnvironment) { self.env = env }

    func reset() { result = nil; isExporting = false; afterExport = nil }

    var exportsLeft: Int { env.quota.remaining }
    var isLimited: Bool { env.quota.isLimited }
    var canPurchase: Bool { env.purchase.canPurchase }

    /// Gold button text: "Ekspor · {n} tersisa" (macOS free) or "Ekspor ke Excel".
    var exportButtonTitle: String {
        isLimited ? Messages.f("M-320", exportsLeft) : Messages.t("M-320.ios")
    }

    /// Gold "Ekspor" button / Cmd-E: the weekly limit first, then asks when rows still need checking.
    func request() {
        guard env.session.document != nil, !isExporting else { return }
        guard checkQuota() else { return }
        let n = env.session.document?.openFlagCount ?? 0
        if n > 0 { env.router.present(.flagsConfirm(count: n)) } else { perform() }
    }

    /// Writes, verifies and saves. `force` skips the flag confirmation (already answered).
    func perform(force: Bool = false, completion: ((Bool) -> Void)? = nil) {
        guard let doc = env.session.document, !isExporting else { completion?(false); return }
        guard checkQuota() else { completion?(false); return }
        isExporting = true
        afterExport = completion
        Task { [weak self] in
            guard let self else { return }
            do {
                let outcome = try await self.env.exportService.export(doc)
                self.isExporting = false
                self.result = outcome
                self.finish(true)
            } catch {
                self.isExporting = false
                self.env.router.present(.saveFailed((error as? SaveFailure) ?? .other(self.env.platform.saveFolderDisplayName)))
                self.finish(false)
            }
        }
    }

    /// macOS free version with 0 left: shows the upgrade panel instead of exporting.
    private func checkQuota() -> Bool {
        env.quota.refresh()
        guard !env.quota.canExport else { return true }
        env.exportWaitingForPurchase = true
        env.router.present(.weeklyLimit)
        PrivacyLog.event("limit.reached")
        return false
    }

    private func finish(_ ok: Bool) {
        let c = afterExport
        afterExport = nil
        c?(ok)
    }

    /// Save-failed pop-up: choose another folder and try again.
    func chooseAnotherLocation() {
        env.router.dismissDialog()
        Task { [weak self] in
            guard let self else { return }
            if await self.env.platform.chooseSaveFolder() { self.perform(force: true) }
        }
    }

    // Every result-card button does its action and then returns to the start screen (owner rule).
    func openInSpreadsheet() { if let u = result?.url { env.platform.openInSpreadsheet(u) }; goHome() }
    func showInFileBrowser() { if let u = result?.url { env.platform.showInFileBrowser(u) }; goHome() }
    /// "Bagikan": start screen once the share sheet closes, whether shared or cancelled.
    func share() {
        guard let u = result?.url else { return }
        env.platform.share(u) { [weak self] in self?.goHome() }
    }
    /// "Selesai".
    func done() { goHome() }
    /// The summary is exported, so no discard pop-up: clear it and show the start screen.
    func goHome() { result = nil; env.perform(.home) }
}
