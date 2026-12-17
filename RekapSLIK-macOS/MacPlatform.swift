// macOS platform services: the XPC PDFTextSource client (restarts the service after a crash), the save
// folder (app folder by default, a user-chosen folder kept as a security-scoped bookmark), Open in
// Excel, Show in Finder, the App Store link and quit.
import AppKit
import Foundation
import SLIKEngine

// MARK: - XPC reader client

/// PDFTextSource backed by the RSPDFReader XPC service. A new connection is made for each document and
/// after a crash; a call that was running when the service died fails with `.readerCrashed`.
actor XPCPDFTextSource: PDFTextSource {
    private var connection: NSXPCConnection?
    private var openedData: Data?

    private func proxy() throws -> any PDFReaderXPCProtocol {
        let c: NSXPCConnection
        if let existing = connection { c = existing } else {
            c = NSXPCConnection(serviceName: PDFReaderXPC.serviceName)
            c.remoteObjectInterface = PDFReaderXPC.interface()
            let id = ObjectIdentifier(c)
            let handler: @Sendable () -> Void = { [weak self] in
                guard let me = self else { return }
                Task { await me.connectionEnded(id) }
            }
            c.invalidationHandler = handler
            c.interruptionHandler = handler
            c.resume()
            connection = c
        }
        return c.remoteObjectProxy as! any PDFReaderXPCProtocol
    }

    /// The service died or the connection closed: forget it (only if it is still the current one).
    private func connectionEnded(_ id: ObjectIdentifier) {
        if let c = connection, ObjectIdentifier(c) == id { connection = nil }
    }

    private func dropConnection() {
        connection?.invalidate()
        connection = nil
    }

    /// Calls the service; an XPC error (service died) becomes `.readerCrashed`.
    private func call<T: Sendable>(_ body: (any PDFReaderXPCProtocol, @escaping @Sendable (Result<T, EngineError>) -> Void) -> Void) async throws -> T {
        if connection == nil { _ = try? proxy() }
        guard let c = connection else { throw EngineError.readerCrashed }
        let result: Result<T, EngineError> = await withCheckedContinuation { cont in
            let once = Once()
            let p = c.remoteObjectProxyWithErrorHandler { _ in
                if once.claim() { cont.resume(returning: .failure(.readerCrashed)) }
            } as! any PDFReaderXPCProtocol
            body(p) { r in if once.claim() { cont.resume(returning: r) } }
        }
        switch result {
        case .success(let v): return v
        case .failure(let e):
            if e == .readerCrashed { dropConnection() }
            throw e
        }
    }

    func open(_ data: Data) async throws -> Int {
        dropConnection()          // fresh service connection per document
        _ = try proxy()
        openedData = data
        return try await call { p, done in
            p.open(data) { n, code, detail in
                done(code == 0 ? .success(n) : .failure(EngineError(code: code, detail: detail) ?? .notIDeb))
            }
        }
    }

    func readPages(_ range: Range<Int>) async throws -> [PageGlyphs] {
        let bytes: Data = try await call { p, done in
            p.readPages(from: range.lowerBound, count: range.count) { d, code in
                if code == 0, let d { done(.success(d)) } else { done(.failure(EngineError(code: code) ?? .readerCrashed)) }
            }
        }
        return try GlyphCodec.decode(bytes)
    }

    func renderPage(_ index: Int, scale: Double) async throws -> PageImage {
        // The page viewer may ask after the service was restarted: reopen the same bytes first.
        if connection == nil, let d = openedData { _ = try await open(d) }
        return try await call { p, done in
            p.renderPage(index, scale: scale) { png, w, h, code in
                if code == 0, let png { done(.success(PageImage(width: w, height: h, png: png))) }
                else { done(.failure(EngineError(code: code) ?? .readerCrashed)) }
            }
        }
    }

    func close() async {
        openedData = nil
        if connection != nil {
            _ = try? await call { (p: any PDFReaderXPCProtocol, done: @escaping @Sendable (Result<Bool, EngineError>) -> Void) in
                p.close { done(.success(true)) }
            }
        }
        dropConnection()
    }
}

/// Resumes a continuation once (reply or error handler, whichever comes first).
final class Once: @unchecked Sendable {
    private let lock = NSLock(); private var done = false
    func claim() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
}

// MARK: - Platform services

@MainActor
final class MacPlatform: PlatformServices {
    private static let bookmarkKey = "saveFolderBookmark"

    func makeTextSource() -> any PDFTextSource { XPCPDFTextSource() }

    /// Default: Documents/RekapSLIK inside the app's container (always writable in the sandbox).
    private var defaultFolder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(AppConfig.appName, isDirectory: true)
    }

    /// User-chosen folder from the bookmark, if any.
    private func bookmarkedFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: [.withSecurityScope]) { UserDefaults.standard.set(fresh, forKey: Self.bookmarkKey) }
        return url
    }

    /// The chosen save folder, kept open to the app from first use until another folder is chosen. The sandbox
    /// lets Finder show, and Excel open, a file outside the app's container only while the app holds access to
    /// it, so access is no longer dropped right after the save (that made "Ekspor terakhir" and "Tampilkan di
    /// Finder" fail with "does not have permission to open").
    private var accessedFolder: URL?

    @discardableResult
    private func accessBookmarkedFolder() -> URL? {
        guard let url = bookmarkedFolder() else {
            accessedFolder?.stopAccessingSecurityScopedResource()
            accessedFolder = nil
            return nil
        }
        if accessedFolder?.standardizedFileURL.path != url.standardizedFileURL.path {
            accessedFolder?.stopAccessingSecurityScopedResource()
            accessedFolder = url.startAccessingSecurityScopedResource() ? url : nil
        }
        return accessedFolder
    }

    var saveFolderDisplayName: String {
        let url = bookmarkedFolder() ?? defaultFolder
        let parent = url.deletingLastPathComponent().lastPathComponent
        return parent.isEmpty ? url.lastPathComponent : "\(FileManager.default.displayName(atPath: url.deletingLastPathComponent().path)) › \(url.lastPathComponent)"
    }

    func save(_ data: Data, fileName: String) throws(SaveFailure) -> URL {
        let custom = bookmarkedFolder()
        let folder = custom ?? defaultFolder
        accessBookmarkedFolder()
        let display = saveFolderDisplayName
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = ExportService.uniqueURL(in: folder, fileName: fileName)
            try data.write(to: url, options: [.withoutOverwriting])
            return url
        } catch let e as CocoaError {
            switch e.code {
            case .fileWriteOutOfSpace: throw .diskFull(display)
            case .fileWriteNoPermission, .fileReadNoPermission, .fileWriteVolumeReadOnly: throw .permission(display)
            default: throw .other(display)
            }
        } catch {
            if (error as NSError).domain == NSPOSIXErrorDomain, (error as NSError).code == Int(ENOSPC) { throw .diskFull(display) }
            throw .other(display)
        }
    }

    func chooseSaveFolder() async -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = bookmarkedFolder() ?? defaultFolder
        guard panel.runModal() == .OK, let url = panel.url,
              let data = try? url.bookmarkData(options: [.withSecurityScope]) else { return false }
        UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
        accessBookmarkedFolder()
        return true
    }

    func openInSpreadsheet(_ url: URL) {
        accessBookmarkedFolder()
        let ws = NSWorkspace.shared
        if let excel = ws.urlForApplication(withBundleIdentifier: "com.microsoft.Excel") {
            ws.open([url], withApplicationAt: excel, configuration: NSWorkspace.OpenConfiguration())
        } else {
            ws.open(url)
        }
    }

    func showInFileBrowser(_ url: URL) {
        accessBookmarkedFolder()
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func share(_ url: URL, completion: @escaping @MainActor () -> Void) {
        guard let view = NSApp.keyWindow?.contentView else { completion(); return }
        let delegate = SharePickerDelegate(completion: completion)
        sharePicker = delegate
        let picker = NSSharingServicePicker(items: [url])
        picker.delegate = delegate
        picker.show(relativeTo: NSRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1), of: view, preferredEdge: .minY)
    }
    /// Kept alive while the share menu is open.
    private var sharePicker: SharePickerDelegate?

    func openAppStore() { NSWorkspace.shared.open(AppConfig.appStoreURL) }

    func quit() { NSApp.terminate(nil) }
}

/// Runs the completion once the share menu closes: a service was chosen, or nil when cancelled.
final class SharePickerDelegate: NSObject, NSSharingServicePickerDelegate {
    let completion: @MainActor () -> Void
    init(completion: @escaping @MainActor () -> Void) { self.completion = completion }
    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        let c = completion
        Task { @MainActor in c() }
    }
}
