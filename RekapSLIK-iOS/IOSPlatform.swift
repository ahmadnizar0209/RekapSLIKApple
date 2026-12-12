// iOS / iPadOS platform services: the in-process PDF reader (PDFium inside the app, no XPC on iOS),
// saving to the app's Documents/RekapSLIK folder (shown in Files as "Di iPhone Saya › RekapSLIK"),
// "Simpan ke File" (fileExporter, a copy to any Files location), Share, Open in Excel and the App Store.
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import SLIKEngine

@MainActor
final class IOSPlatform: PlatformServices {
    /// Kept alive while the "Open in" menu is on screen.
    private var documentController: UIDocumentInteractionController?

    func makeTextSource() -> any PDFTextSource { InProcessPDFTextSource() }

    private var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(AppConfig.appName, isDirectory: true)
    }

    var saveFolderDisplayName: String { Messages.t("X-108") }

    func save(_ data: Data, fileName: String) throws(SaveFailure) -> URL {
        let display = saveFolderDisplayName
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = ExportService.uniqueURL(in: folder, fileName: fileName)
            try data.write(to: url, options: [.withoutOverwriting, .completeFileProtectionUntilFirstUserAuthentication])
            return url
        } catch let e as CocoaError {
            switch e.code {
            case .fileWriteOutOfSpace: throw .diskFull(display)
            case .fileWriteNoPermission, .fileWriteVolumeReadOnly: throw .permission(display)
            default: throw .other(display)
            }
        } catch {
            if (error as NSError).domain == NSPOSIXErrorDomain, (error as NSError).code == Int(ENOSPC) { throw .diskFull(display) }
            throw .other(display)
        }
    }

    /// iOS saves in the app folder; another place is reached with "Simpan ke File" on the result screen.
    func chooseSaveFolder() async -> Bool { false }

    /// "Buka di Excel": the system "Open in" menu (Excel, Numbers, …) for the saved file.
    func openInSpreadsheet(_ url: URL) {
        guard let view = Self.topViewController()?.view else { return }
        let c = UIDocumentInteractionController(url: url)
        c.uti = UTType.xlsx.identifier
        documentController = c
        let rect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 80, width: 1, height: 1)
        if !c.presentOpenInMenu(from: rect, in: view, animated: true) {
            UIApplication.shared.open(url)
        }
    }

    /// "Tampilkan di File": opens the Files app at the RekapSLIK folder.
    func showInFileBrowser(_ url: URL) {
        let path = url.deletingLastPathComponent().path
        guard let files = URL(string: "shareddocuments://" + (path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path)) else { return }
        UIApplication.shared.open(files)
    }

    func share(_ url: URL, completion: @escaping @MainActor () -> Void) {
        guard let top = Self.topViewController() else { completion(); return }
        let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        vc.completionWithItemsHandler = { _, _, _, _ in Task { @MainActor in completion() } }
        if let pop = vc.popoverPresentationController {   // iPad
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            pop.permittedArrowDirections = []
        }
        top.present(vc, animated: true)
    }

    func openAppStore() { UIApplication.shared.open(AppConfig.appStoreURL) }

    func quit() {}

    static func topViewController() -> UIViewController? {
        var vc = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        while let presented = vc?.presentedViewController { vc = presented }
        return vc
    }
}

extension UTType {
    static let xlsx = UTType("org.openxmlformats.spreadsheetml.sheet") ?? .spreadsheet
}

/// The saved workbook for "Simpan ke File" (fileExporter writes a copy where the user chooses).
struct XlsxExportFile: FileDocument {
    static let readableContentTypes: [UTType] = [.xlsx]
    var data: Data

    init(url: URL) { data = (try? Data(contentsOf: url)) ?? Data() }
    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
