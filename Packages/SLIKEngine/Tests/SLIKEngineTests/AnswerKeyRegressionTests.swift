// Accuracy gate: every sample iDeb against the answer key, cell by cell, plus negative inputs.
//
// Real iDeb samples never live in this repository. They are read from $REKAPSLIK_SAMPLES (default: the
// owner's Dokumentasi/RekapSLIK/Rujukan folder next to this project). The answer key is
// poc/answer-key/AnswerKey_PoC.xlsx; the prototype's full workbooks (poc/output-preview) are the
// cell-by-cell baseline for the whole sheet. When a file is missing the test is skipped (XCTSkip) with
// the reason, never reported as passed. Failure messages name cells, never debtor values.
import XCTest
import Foundation
@testable import SLIKEngine
#if canImport(CoreText)
import CoreGraphics
import CoreText
#endif

// MARK: - Shared fixtures

enum Fixtures {
    /// RekapSLIK project root (…/RekapSLIK).
    static let root: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    static var samplesDir: URL {
        if let p = ProcessInfo.processInfo.environment["REKAPSLIK_SAMPLES"], !p.isEmpty { return URL(fileURLWithPath: p, isDirectory: true) }
        return root.deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Dokumentasi/RekapSLIK/Rujukan", isDirectory: true)
    }
    static var answerKey: URL { root.appendingPathComponent("poc/answer-key/AnswerKey_PoC.xlsx") }
    static var previewDir: URL { root.appendingPathComponent("poc/output-preview", isDirectory: true) }
    static var template: URL { samplesDir.appendingPathComponent("TemplateOutput.xlsx") }

    /// Sample iDeb PDFs: every PDF in the samples folder except the SLIK data-structure manual.
    static func samplePDFs() throws -> [URL] {
        let dir = samplesDir
        guard FileManager.default.fileExists(atPath: dir.path) else {
            throw XCTSkip("Sample folder not found (set REKAPSLIK_SAMPLES): \(dir.path)")
        }
        let pdfs = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "pdf" && !$0.lastPathComponent.hasPrefix("Struktur Data") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if pdfs.isEmpty { throw XCTSkip("No sample iDeb PDFs in \(dir.path)") }
        return pdfs
    }

    /// File-name stem used by the app ("RekapSLIK_<Nama>_…").
    static func safeName(_ s: String) -> String {
        s.replacingOccurrences(of: "[^A-Za-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    // MARK: fictitious iDeb layout text (no real data)

    struct FIdentity {
        var nama = "BUDI CONTOH", nik = "3200000000000001", npwp = "", dob = "01 Januari 1980", pelapor = "Bank Contoh"
        var street = "JL CONTOH NO 1", kel = "SUKAMAJU", kec = "CIBEUNYING", kab = "KOTA CONTOH", pos = "40123"
    }
    struct FFacility {
        var code = "002", bank = "Bank Contoh", baki = "Rp 1.000.000,00", kondisi = "Fasilitas Aktif"
        var plafon = "Rp 2.000.000,00", rate = "10,5 %", guna = "Konsumsi", jenis = "Kredit Contoh"
        var akhir: String? = "01 Februari 2020", awal: String? = "01 Januari 2020"
        var mulai = "01 Januari 2020", jt = "01 Januari 2025", kualitas = "1 - Lancar", frek = "0"
        var kols: [Int] = [1, 1, 2, 1]
        var page = 1
    }

    static func pad(_ cols: [(String, Int)]) -> String {
        var s = ""
        for (t, at) in cols { if s.count < at { s += String(repeating: " ", count: at - s.count) } else if !s.isEmpty { s += "  " }; s += t }
        return s
    }

    static func individuText(_ ids: [FIdentity], _ facs: [FFacility], ringkasan: String? = "Rp 1.000.000,00",
                             business: Bool = false) -> String {
        var p1 = "                 Informasi Debitur\nSistem Layanan Informasi Keuangan\n\n"
        p1 += pad([("Informasi diberikan oleh pelapor", 0), ("Nomor Laporan", 60)]) + "\n\n"
        if business {
            p1 += pad([("Nama Debitur", 0), ("NPWP", 30), ("No/Tgl Akta", 50), ("Pelapor", 80)]) + "\n"
            p1 += "PT CONTOH JAYA   Bentuk BU   PT\n\n"
        } else {
            p1 += pad([("Nama Sesuai Identitas", 0), ("Jenis Kelamin", 40)]) + "\n"
            p1 += pad([(ids.first?.nama ?? "BUDI CONTOH", 0), ("Laki-laki", 40)]) + "\n\n"
        }
        for i in ids {
            p1 += pad([(i.nama, 0), ("NIK / NPWP", 30), ("Tanggal Lahir", 60), (i.pelapor + " /", 85)]) + "\n"
            p1 += pad([(i.nik, 4), (i.npwp, 30), (i.dob, 60)]) + "\n\n"
            p1 += pad([("Alamat", 0), ("Kelurahan", 30), ("Kecamatan", 45), ("Kabupaten", 60), ("Kode Pos", 75), ("Negara", 88)]) + "\n"
            p1 += pad([(i.street, 0), (i.kel, 30), (i.kec, 45), (i.kab, 60), (i.pos, 75), ("Indonesia", 88)]) + "\n"
            p1 += "Pekerjaan   Karyawan\n\n"
        }
        if let ringkasan { p1 += "Ringkasan Fasilitas\n" + pad([("Baki Debet", 0), (ringkasan, 30)]) + "\n\n" }
        let maxPage = max(1, facs.map(\.page).max() ?? 1)
        var pages = [String](repeating: "", count: maxPage)
        pages[0] = p1
        for f in facs {
            var b = "Kredit/Pembiayaan\n"
            b += pad([("Pelapor", 0), ("Cabang", 30), ("Baki Debet", 55), ("Tanggal Update", 80)]) + "\n\n"
            b += pad([("\(f.code) - \(f.bank)", 0), ("Cabang Utama", 30), (f.baki, 55), ("01 Januari 2026", 80)]) + "\n"
            b += pad([("Kondisi", 0), (f.kondisi, 30)]) + "\n"
            b += pad([("Plafon", 0), (f.plafon, 30)]) + "\n"
            b += pad([("Suku Bunga/Imbalan", 0), (f.rate, 30)]) + "\n"
            b += pad([("Jenis Penggunaan", 0), (f.guna, 30)]) + "\n"
            b += pad([("Jenis Kredit/Pembiayaan", 0), (f.jenis, 30)]) + "\n"
            if let a = f.akhir { b += pad([("Tanggal Akad Akhir", 0), (a, 30)]) + "\n" }
            if let a = f.awal { b += pad([("Tanggal Akad Awal", 0), (a, 30)]) + "\n" }
            b += pad([("Tanggal Mulai", 0), (f.mulai, 30)]) + "\n"
            b += pad([("Tanggal Jatuh Tempo", 0), (f.jt, 30)]) + "\n"
            b += pad([("Kualitas", 0), (f.kualitas, 30)]) + "\n"
            b += pad([("Frekuensi Restrukturisasi", 0), (f.frek, 30)]) + "\n"
            b += "Riwayat Kol\n" + "   " + f.kols.map { "\($0) 0" }.joined(separator: "   ") + "\n"
            b += "Agunan\nTidak ada\n\n"
            pages[f.page - 1] += b
        }
        return pages.joined(separator: "\u{0C}") + "\u{0C}"
    }

    #if canImport(CoreText)
    // MARK: synthetic PDFs (fictitious text, generated at test time)

    /// PDF with `pages` pages of text lines (nil lines = blank page), optionally password-protected.
    static func pdf(pages: Int, lines: (Int) -> [String] = { _ in [] }, password: String? = nil, image: Bool = false) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        var aux: [CFString: Any] = [:]
        if let password { aux[kCGPDFContextUserPassword] = password; aux[kCGPDFContextOwnerPassword] = password }
        let consumer = CGDataConsumer(data: data as CFMutableData)!
        let ctx = CGContext(consumer: consumer, mediaBox: &box, aux as CFDictionary)!
        let font = CTFontCreateWithName("Helvetica" as CFString, 8, nil)
        for p in 0..<pages {
            ctx.beginPDFPage(nil)
            if image {
                ctx.setFillColor(CGColor(gray: 0.2, alpha: 1))
                for k in 0..<40 { ctx.fill(CGRect(x: 40 + Double(k % 8) * 60, y: 700 - Double(k / 8) * 30, width: 50, height: 8)) }
            }
            for (i, line) in lines(p).enumerated() {
                let attr = NSAttributedString(string: line, attributes: [kCTFontAttributeName as NSAttributedString.Key: font])
                let ct = CTLineCreateWithAttributedString(attr)
                ctx.textPosition = CGPoint(x: 36, y: 760 - Double(i) * 11)
                CTLineDraw(ct, ctx)
            }
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return data as Data
    }

    /// Dense fictitious text page (about 60 lines of facility-like rows).
    static func denseLines(_ page: Int) -> [String] {
        (0..<62).map { i in "Baris \(page)-\(i)   Kredit/Pembiayaan   Rp 1.234.567,00   01 Januari 2020   Fasilitas Aktif   Kol 1" }
    }
    #endif
}

// MARK: - Regression

final class AnswerKeyRegressionTests: XCTestCase {

    /// Full engine run on one sample PDF (in-process PDFium).
    func run(_ pdf: URL) async throws -> RekapDocument {
        let data = try Data(contentsOf: pdf)
        let type = try await detectType(data)
        let engine = SLIKEngine(source: InProcessPDFTextSource())
        return try await engine.process(pdf: data, fileName: pdf.lastPathComponent, chosen: type)
    }

    func detectType(_ data: Data) async throws -> DebtorType {
        let engine = SLIKEngine(source: InProcessPDFTextSource())
        do { _ = try await engine.process(pdf: data, fileName: "", chosen: .individu); return .individu }
        catch EngineError.typeMismatch(let detected) { return detected }
    }

    /// Every sample: the engine's workbook equals the prototype's workbook cell by cell, and the facility
    /// values equal the manual answer key.
    func testSamplesAgainstAnswerKey() async throws {
        #if !canImport(pdfium)
        throw XCTSkip("PDFium is not linked on this platform")
        #else
        let pdfs = try Fixtures.samplePDFs()
        guard FileManager.default.fileExists(atPath: Fixtures.answerKey.path) else {
            throw XCTSkip("Answer key not found: \(Fixtures.answerKey.path)")
        }
        let key = try XlsxReader.read(try Data(contentsOf: Fixtures.answerKey))
        let previews = (try? FileManager.default.contentsOfDirectory(at: Fixtures.previewDir, includingPropertiesForKeys: nil)) ?? []
        var report: [String] = []
        var checkedSheets = 0, checkedPreviews = 0
        for pdf in pdfs {
            let stem = pdf.deletingPathExtension().lastPathComponent
            let doc = try await run(pdf)
            let bytes = try SLIKEngine.write(doc)
            let ours = try XlsxReader.read(bytes)

            // 1. Prototype workbook, cell by cell (values and formulas, every sheet).
            let safe = Fixtures.safeName(doc.debtorName.isEmpty ? stem : doc.debtorName)
            if let pv = previews.first(where: { $0.lastPathComponent.hasPrefix("RekapSLIK_\(safe)_") }) {
                checkedPreviews += 1
                let base = try XlsxReader.read(try Data(contentsOf: pv))
                var diffs: [String] = []
                if base.sheetNames != ours.sheetNames { diffs.append("<sheet names>") }
                for (i, name) in base.sheetNames.enumerated() where i < ours.cells.count {
                    let a = base.cells[i], b = ours.cells[i]
                    for ref in Set(a.keys).union(b.keys).sorted() where !sameCell(a[ref], b[ref]) { diffs.append("\(name)!\(ref)") }
                }
                // Known, accepted difference (PoC result): RIDI RASMIN address 7 of 7, where the Swift text
                // layer keeps the street in reading order (pdftotext put the Kelurahan inside the street).
                let accepted = stem.uppercased().hasPrefix("RIDI") ? Set(["SLIK Individu!D9"]) : []
                let unexpected = diffs.filter { !accepted.contains($0) }
                report.append("\(stem): preview diff cells \(diffs.count) (unexpected \(unexpected.count))")
                XCTAssertTrue(unexpected.isEmpty, "\(stem): cells differ from the prototype workbook: \(unexpected.prefix(20))")
            } else {
                report.append("\(stem): no prototype workbook in poc/output-preview")
            }

            // 2. Manual answer key (facility table and summary).
            if let si = key.sheetNames.firstIndex(of: stem) {
                checkedSheets += 1
                let diffs = compareWithKey(doc, key.cells[si])
                report.append("\(stem): answer-key diff cells \(diffs.count)")
                XCTAssertTrue(diffs.isEmpty, "\(stem): answer-key cells differ: \(diffs)")
            } else {
                report.append("\(stem): not in the answer key")
            }
        }
        print("ANSWER-KEY REGRESSION\n" + report.joined(separator: "\n") + "\nanswer-key sheets checked: \(checkedSheets), prototype workbooks checked: \(checkedPreviews)")
        XCTAssertGreaterThan(checkedSheets + checkedPreviews, 0, "No sample could be compared")
        #endif
    }

    func sameCell(_ a: String?, _ b: String?) -> Bool {
        if a == b { return true }
        if let a, let b, let x = Double(a), let y = Double(b) { return abs(x - y) < 1e-9 }
        return (a ?? "") == (b ?? "")
    }

    /// Compares the document with one answer-key sheet. Returns the differing answer-key cells.
    func compareWithKey(_ doc: RekapDocument, _ k: [String: String]) -> [String] {
        var diffs: [String] = []
        func num(_ s: String?) -> Decimal? { s.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } }
        func eqInt(_ ref: String, _ v: Int?) { if num(k[ref]) != v.map({ Decimal($0) }) { diffs.append(ref) } }
        func eqDec(_ ref: String, _ v: Decimal?) { if num(k[ref]) != v && !(k[ref] == nil && v == nil) { diffs.append(ref) } }
        func eqText(_ ref: String, _ v: String?) { if (k[ref] ?? "") != (v ?? "") { diffs.append(ref) } }
        let facs = doc.facilities
        eqInt("B3", facs.count)
        eqInt("B4", Set(facs.map(\.namaBank)).count)
        eqDec("B5", facs.reduce(Decimal(0)) { $0 + ($1.outstanding ?? 0) })
        if k["B6"] != nil || doc.ringkasan != nil { eqDec("B6", doc.ringkasan) }
        let chk = doc.check
        eqText("B7", chk.status == .notAvailable ? "Tidak ada data" : chk.excelWord)
        let kw = facs.compactMap(\.kolTerburuk).filter { $0 != 0 }.max()
        if let kw { eqInt("B8", kw) } else { eqText("B8", "-") }
        eqText("B9", facs.contains { $0.flagRestrukturisasi == "Ya" } ? "Ya" : "Tidak")
        // Facility rows from row 12, in iDeb order.
        let keyRows = k.keys.compactMap { r -> Int? in r.hasPrefix("A") ? Int(r.dropFirst()) : nil }.filter { $0 >= 12 }.sorted()
        if keyRows.count != facs.count { diffs.append("rows: key \(keyRows.count) vs engine \(facs.count)") }
        for (i, r) in keyRows.enumerated() where i < facs.count {
            let f = facs[i]
            eqText("B\(r)", f.namaBank)
            eqDec("C\(r)", f.plafond)
            eqDec("D\(r)", f.outstanding)
            let keyRate = k["E\(r)"].flatMap { Double($0.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
            if let a = keyRate, let b = f.pricing { if abs(a - b * 100) > 1e-9 { diffs.append("E\(r)") } } else if (keyRate == nil) != (f.pricing == nil) { diffs.append("E\(r)") }
            eqText("F\(r)", f.kegunaan)
            eqText("G\(r)", f.jenisFasilitas)
            if ValueParsers.iDebDate(k["H\(r)"]) != f.tanggalAkadTermuda { diffs.append("H\(r)") }
            if ValueParsers.iDebDate(k["I\(r)"]) != f.tanggalJatuhTempo { diffs.append("I\(r)") }
            eqInt("J\(r)", f.tenor)
            eqInt("K\(r)", f.kolTerburuk)
            let kn = k["L\(r)"].flatMap { $0.first.flatMap { Int(String($0)) } }
            if kn != f.kolTerkini { diffs.append("L\(r)") }
            eqText("M\(r)", f.flagRestrukturisasi)
            eqInt("N\(r)", f.page)
            let keyReview = (k["O\(r)"] ?? "").contains("akad kosong")
            if keyReview != f.flags.contains(.akadEmpty) { diffs.append("O\(r)") }
        }
        return diffs
    }

    // MARK: negative inputs

    func expectError(_ data: Data, _ check: (EngineError) -> Bool, _ label: String) async {
        let engine = SLIKEngine(source: InProcessPDFTextSource())
        do {
            _ = try await engine.process(pdf: data, fileName: label, chosen: .individu)
            XCTFail("\(label): expected an error, got a document")
        } catch let e as EngineError {
            XCTAssertTrue(check(e), "\(label): unexpected error \(e)")
        } catch {
            XCTFail("\(label): non-engine error \(error)")
        }
    }

    func testNegativeInputs() async throws {
        #if !canImport(pdfium) || !canImport(CoreText)
        throw XCTSkip("PDFium or CoreText not available on this platform")
        #else
        await expectError(Data(), { $0 == .notIDeb }, "empty")
        await expectError(Data("not a pdf at all".utf8), { $0 == .notIDeb }, "garbage")
        await expectError(Fixtures.pdf(pages: 2, image: true), { $0 == .noTextLayer }, "scan")
        await expectError(Fixtures.pdf(pages: 1, lines: { _ in ["Laporan keuangan contoh", "Neraca dan laba rugi"] }), { $0 == .notIDeb }, "non-iDeb")
        await expectError(Fixtures.pdf(pages: 1, lines: { _ in ["Rahasia"] }, password: "rahasia"), { $0 == .passwordProtected }, "encrypted")
        let text = Fixtures.pdf(pages: 3, lines: Fixtures.denseLines)
        await expectError(text.prefix(text.count * 2 / 5), { [.notIDeb, .noTextLayer, .unknownLayout].contains($0) }, "truncated")
        await expectError(Fixtures.pdf(pages: 1_001), { if case .tooManyPages(let n) = $0 { return n == 1_001 }; return false }, ">1000 pages")
        // Real non-iDeb PDF from the samples folder, when present (the SLIK data-structure manual).
        if let manual = try? FileManager.default.contentsOfDirectory(at: Fixtures.samplesDir, includingPropertiesForKeys: nil)
            .first(where: { $0.lastPathComponent.hasPrefix("Struktur Data") }) {
            await expectError(try Data(contentsOf: manual), { $0 == .notIDeb }, "SLIK manual")
        }
        #endif
    }

    /// Choosing the wrong debtor type raises the mismatch with the detected type.
    func testTypeMismatchOnFictitiousText() throws {
        let text = Fixtures.individuText([Fixtures.FIdentity()], [Fixtures.FFacility()])
        XCTAssertThrowsError(try SLIKEngine.document(fromLayoutText: text, chosen: .badanUsaha)) { e in
            XCTAssertEqual(e as? EngineError, .typeMismatch(detected: .individu))
        }
    }
}
