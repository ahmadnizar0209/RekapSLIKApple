// Start screen: debtor type choice, open a file (panel or drag-and-drop), recent exports, the inline
// error card (Screen 6) and the hero tiles.
import Foundation
import Observation
import SLIKEngine

@MainActor
@Observable
final class StartViewModel {
    @ObservationIgnored unowned let env: AppEnvironment

    var debtorType: DebtorType {
        didSet { env.settings.defaultDebtorType = debtorType }
    }
    /// Red card shown in place of the drop zone after a failed open.
    var errorCard: ErrorCard?
    /// Shows the file importer (Cmd-O, "Buka iDeb", "Pilih file lain").
    var showImporter = false
    var isDropTargeted = false

    struct ErrorCard: Equatable {
        var text: Messages.ErrorText
        var fileName: String
        var detail: String?
        /// M-905 offers "Perbarui di App Store".
        var offersUpdate: Bool
    }

    init(env: AppEnvironment) {
        self.env = env
        debtorType = env.settings.defaultDebtorType
    }

    var recentExports: [RecentExport] { env.settings.recentExports }
    /// Hero tile "{n}/7 ekspor minggu ini" (stub until M3: always the full weekly allowance).
    var exportsLeft: Int { env.quota.remaining }

    /// Opens a user-selected PDF (security-scoped URL from the panel or a drop).
    func open(_ url: URL) {
        if env.session.document != nil {
            env.leaveDocument(.openFile(url))
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data: Data
        do {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if size > EngineLimits.maxFileSize { throw EngineError.fileTooLarge(size) }
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        } catch let e as EngineError {
            show(e, fileName: url.lastPathComponent)
            return
        } catch {
            show(.notIDeb, fileName: url.lastPathComponent)
            return
        }
        errorCard = nil
        env.processing.start(data: data, fileName: url.lastPathComponent, type: debtorType)
    }

    /// Shows an engine failure as the red card.
    func show(_ e: EngineError, fileName: String) {
        guard let text = Messages.error(e) else { errorCard = nil; return }
        var detail: String? = nil
        if case .tooManyPages(let n) = e { detail = Messages.f("X-010", n) }
        errorCard = ErrorCard(text: text, fileName: fileName, detail: detail, offersUpdate: e == .unknownLayout)
        PrivacyLog.failure("open.failed", code: e.code)
    }

    func chooseAnotherFile() {
        errorCard = nil
        showImporter = true
    }

    func openAppStore() { env.platform.openAppStore() }

    /// History only: the Excel file is never deleted.
    func removeRecent(_ r: RecentExport) { env.settings.removeRecent(id: r.id) }
    func clearRecent() { env.settings.clearRecent() }

    func showRecent(_ r: RecentExport) {
        guard let p = r.path else { return }
        env.platform.showInFileBrowser(URL(fileURLWithPath: p))
    }
}
