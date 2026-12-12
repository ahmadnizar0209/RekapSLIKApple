// RSPDFReader XPC service: runs PDFium in its own sandboxed process with no entitlements (no network,
// no files), returns glyphs and page images, and dies alone on a bad PDF (the app restarts it).
import Foundation
import SLIKEngine

/// One instance per connection: holds that connection's open document.
final class RSPDFReaderService: NSObject, PDFReaderXPCProtocol, @unchecked Sendable {
    private let source = InProcessPDFTextSource()

    func open(_ data: Data, reply: @escaping @Sendable (Int, Int, Int) -> Void) {
        let src = source
        Task {
            do { reply(try await src.open(data), 0, 0) }
            catch let e as EngineError {
                var detail = 0
                if case .tooManyPages(let n) = e { detail = n } else if case .fileTooLarge(let n) = e { detail = n }
                reply(0, e.code, detail)
            } catch { reply(0, EngineError.notIDeb.code, 0) }
        }
    }

    func readPages(from: Int, count: Int, reply: @escaping @Sendable (Data?, Int) -> Void) {
        let src = source
        Task {
            do { reply(GlyphCodec.encode(try await src.readPages(from..<(from + max(0, count)))), 0) }
            catch { reply(nil, (error as? EngineError)?.code ?? EngineError.notIDeb.code) }
        }
    }

    func renderPage(_ index: Int, scale: Double, reply: @escaping @Sendable (Data?, Int, Int, Int) -> Void) {
        let src = source
        Task {
            do { let img = try await src.renderPage(index, scale: min(max(scale, 0.5), 4)); reply(img.png, img.width, img.height, 0) }
            catch { reply(nil, 0, 0, (error as? EngineError)?.code ?? EngineError.notIDeb.code) }
        }
    }

    func close(reply: @escaping @Sendable () -> Void) {
        let src = source
        Task { await src.close(); reply() }
    }
}

final class ServiceDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = PDFReaderXPC.interface()
        connection.exportedObject = RSPDFReaderService()
        connection.resume()
        return true
    }
}

@main
enum RSPDFReaderMain {
    static func main() {
        let delegate = ServiceDelegate()
        let listener = NSXPCListener.service()
        listener.delegate = delegate
        listener.resume()   // never returns
    }
}
