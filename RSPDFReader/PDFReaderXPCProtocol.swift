// XPC interface of the RSPDFReader service (compiled into the service and the Mac app).
// The service holds one open document per connection:
//   open(data)            -> page count, or an EngineError code
//   readPages(from,count) -> glyphs with positions (GlyphCodec), or an error code
//   renderPage(n, scale)  -> PNG page image, or an error code
//   close()
// Only bytes cross the boundary: the service never sees a file path and has no network or file access.
import Foundation

enum PDFReaderXPC {
    static let serviceName = "com.AhmadNizarHidayat.RekapSLIK.mac.RSPDFReader"

    static func interface() -> NSXPCInterface { NSXPCInterface(with: PDFReaderXPCProtocol.self) }
}

@objc(RSPDFReaderXPCProtocol)
protocol PDFReaderXPCProtocol {
    /// Reply: (pageCount, errorCode, errorDetail). errorCode 0 = success (EngineError.code otherwise).
    func open(_ data: Data, reply: @escaping @Sendable (Int, Int, Int) -> Void)
    /// Reply: (GlyphCodec bytes, errorCode).
    func readPages(from: Int, count: Int, reply: @escaping @Sendable (Data?, Int) -> Void)
    /// Reply: (PNG bytes, width, height, errorCode).
    func renderPage(_ index: Int, scale: Double, reply: @escaping @Sendable (Data?, Int, Int, Int) -> Void)
    func close(reply: @escaping @Sendable () -> Void)
}
