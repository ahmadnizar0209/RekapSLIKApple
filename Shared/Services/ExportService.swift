// Export: file name RekapSLIK_<Nama>_<yyyy-mm-dd>.xlsx (safe characters, never overwriting silently),
// workbook + read-back check (SLIKEngine.write, off the main actor), save through the platform, then
// report "completed" so the weekly counter and the recent list update. A failed export counts nothing.
import Foundation
import SLIKEngine

struct ExportOutcome: Equatable {
    var url: URL
    var fileName: String
    var folderDisplayName: String
    var facilityCount: Int
    var flaggedCount: Int
    var editedCount: Int
    var check: CheckResult.Status
}

@MainActor
final class ExportService {
    let platform: any PlatformServices
    let quota: any ExportQuotaProviding
    let settings: SettingsStore
    let session: SessionStore

    init(platform: any PlatformServices, quota: any ExportQuotaProviding, settings: SettingsStore, session: SessionStore) {
        self.platform = platform; self.quota = quota; self.settings = settings; self.session = session
    }

    /// "RekapSLIK_BUDI_SANTOSO_2026-12-12.xlsx"; the PDF name is used when the iDeb has no name.
    static func fileName(for doc: RekapDocument, date: Date = Date()) -> String {
        let base = doc.debtorName.isEmpty ? (doc.source.fileName as NSString).deletingPathExtension : doc.debtorName
        var safe = base.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        if safe.isEmpty { safe = "iDeb" }
        if safe.count > 80 { safe = String(safe.prefix(80)) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return "RekapSLIK_\(safe)_\(f.string(from: date)).xlsx"
    }

    /// "Name.xlsx", then "Name (2).xlsx", "Name (3).xlsx" …: never overwrites.
    nonisolated static func uniqueURL(in folder: URL, fileName: String) -> URL {
        let base = (fileName as NSString).deletingPathExtension, ext = (fileName as NSString).pathExtension
        var url = folder.appendingPathComponent(fileName)
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) (\(n)).\(ext)")
            n += 1
        }
        return url
    }

    func export(_ doc: RekapDocument) async throws(SaveFailure) -> ExportOutcome {
        let data: Data
        do {
            data = try await Task.detached(priority: .userInitiated) { try SLIKEngine.write(doc) }.value
        } catch {
            PrivacyLog.failure("export.verification", code: (error as? EngineError)?.code ?? 0)
            throw .verification
        }
        let url = try platform.save(data, fileName: Self.fileName(for: doc))
        quota.recordExport()
        settings.addRecent(RecentExport(fileName: url.lastPathComponent, date: Date(), debtorType: doc.debtorType, path: url.path))
        session.markExported()
        PrivacyLog.event("export.completed")
        return ExportOutcome(url: url, fileName: url.lastPathComponent, folderDisplayName: platform.saveFolderDisplayName,
                             facilityCount: doc.facilities.count, flaggedCount: doc.openFlagCount,
                             editedCount: doc.editedCount, check: doc.check.status)
    }
}
