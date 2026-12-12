// Speed, memory and cancel. Synthetic PDFs (fictitious dense text) are generated at test time.
// Targets: 50 pages < 10 s, 1,000 pages < 60 s, memory < 1 GB, cancel stops between pages.
import XCTest
@testable import SLIKEngine
#if canImport(Darwin)
import Darwin
#endif

final class PerformanceTests: XCTestCase {

    /// Reader + layout + parsers on a synthetic PDF; returns seconds.
    func pipelineSeconds(pages: Int) async throws -> Double {
        #if canImport(CoreText) && canImport(pdfium)
        let pdf = Fixtures.pdf(pages: pages, lines: Fixtures.denseLines)
        let src = InProcessPDFTextSource()
        let t0 = Date()
        let n = try await src.open(pdf)
        XCTAssertEqual(n, pages)
        var all: [PageGlyphs] = []
        var i = 0
        while i < n { all += try await src.readPages(i..<min(n, i + 8)); i += 8 }
        let text = LayoutRebuilder.render(all)
        _ = IdentityParser.parse(text, business: false)
        _ = try FacilityParser.parse(text)
        await src.close()
        return Date().timeIntervalSince(t0)
        #else
        throw XCTSkip("PDFium or CoreText not available on this platform")
        #endif
    }

    func test50PagesUnder10Seconds() async throws {
        let s = try await pipelineSeconds(pages: 50)
        print("PERFORMANCE 50 synthetic pages: \(String(format: "%.2f", s)) s")
        XCTAssertLessThan(s, 10)
    }

    func test1000PagesUnder60SecondsAndUnder1GB() async throws {
        let s = try await pipelineSeconds(pages: 1_000)
        let mb = Double(Self.residentBytes()) / 1_048_576
        print("PERFORMANCE 1000 synthetic pages: \(String(format: "%.2f", s)) s, resident \(String(format: "%.0f", mb)) MB")
        XCTAssertLessThan(s, 60)
        XCTAssertLessThan(mb, 1024)
    }

    /// The real 41-page sample (when present) through the whole engine, including the workbook.
    func testRealSampleUnder10Seconds() async throws {
        #if canImport(pdfium)
        let pdfs = try Fixtures.samplePDFs()
        guard let largest = pdfs.max(by: { (try? Data(contentsOf: $0).count) ?? 0 < (try? Data(contentsOf: $1).count) ?? 0 }) else { return }
        let data = try Data(contentsOf: largest)
        let engine = SLIKEngine(source: InProcessPDFTextSource())
        let t0 = Date()
        var doc: RekapDocument
        do { doc = try await engine.process(pdf: data, fileName: "sample", chosen: .individu) }
        catch EngineError.typeMismatch { doc = try await engine.process(pdf: data, fileName: "sample", chosen: .badanUsaha) }
        _ = try SLIKEngine.write(doc)
        let s = Date().timeIntervalSince(t0)
        print("PERFORMANCE largest sample (\(doc.source.pageCount) pages): \(String(format: "%.2f", s)) s")
        XCTAssertLessThan(s, 10)
        #else
        throw XCTSkip("PDFium not available on this platform")
        #endif
    }

    func testCancelStopsProcessing() async throws {
        #if canImport(CoreText) && canImport(pdfium)
        let pdf = Fixtures.pdf(pages: 40, lines: Fixtures.denseLines)
        let engine = SLIKEngine(source: InProcessPDFTextSource(), batchSize: 2)
        let token = CancelToken()
        let seen = Counter()
        do {
            _ = try await engine.process(pdf: pdf, fileName: "x", chosen: .individu, progress: { p in
                if p.step == .readingPDF && p.page >= 4 { token.cancel() }
                seen.add(p.page)
            }, cancel: token)
            XCTFail("expected cancel")
        } catch let e as EngineError {
            XCTAssertEqual(e, .cancelled)
        }
        XCTAssertLessThan(seen.max, 40, "stopped before reading every page")
        #else
        throw XCTSkip("PDFium or CoreText not available on this platform")
        #endif
    }

    final class Counter: @unchecked Sendable {
        private let lock = NSLock(); private var m = 0
        func add(_ v: Int) { lock.lock(); m = Swift.max(m, v); lock.unlock() }
        var max: Int { lock.lock(); defer { lock.unlock() }; return m }
    }

    static func residentBytes() -> UInt64 {
        #if canImport(Darwin)
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? info.resident_size_max : 0
        #else
        return 0
        #endif
    }
}
