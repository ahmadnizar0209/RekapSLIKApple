// Excel writer: template-identical layout, sheet naming, typed values, edited fill, formula-injection
// safety and the read-back check (fictitious data only).
import XCTest
@testable import SLIKEngine

final class XlsxWriterTests: XCTestCase {
    typealias I = Fixtures.FIdentity
    typealias F = Fixtures.FFacility

    func doc(_ ids: [I] = [I()], _ facs: [F] = [F()]) throws -> RekapDocument {
        try SLIKEngine.document(fromLayoutText: Fixtures.individuText(ids, facs), chosen: .individu)
    }

    /// The generated empty layout equals TemplateOutput.xlsx cell by cell (both sheets).
    func testTemplateIdentical() throws {
        guard FileManager.default.fileExists(atPath: Fixtures.template.path) else {
            throw XCTSkip("TemplateOutput.xlsx not found (set REKAPSLIK_SAMPLES): \(Fixtures.template.path)")
        }
        let template = try XlsxReader.read(try Data(contentsOf: Fixtures.template))
        let sheets = XlsxWriter.templateSheets()
        let ours = try XlsxReader.read(XlsxWriter.package(sheets))
        XCTAssertEqual(ours.sheetNames, template.sheetNames)
        for (i, name) in template.sheetNames.enumerated() where i < ours.cells.count {
            XCTAssertEqual(ours.cells[i], template.cells[i], "\(name): cells differ from the template")
            XCTAssertEqual(ours.fills[i], template.fills[i], "\(name): fills differ from the template")
        }
    }

    func testSheetNaming() throws {
        let two = try doc([I(), I(nik: "3200000000000009", pelapor: "Bank Lain")])
        XCTAssertEqual(XlsxWriter.sheetNames(two), ["SLIK Individu", "SLIK Individu (2)"])
        let book = try XlsxReader.read(try SLIKEngine.write(two))
        XCTAssertEqual(book.sheetNames, ["SLIK Individu", "SLIK Individu (2)"])
        var bu = two
        bu.debtorType = .badanUsaha
        XCTAssertEqual(XlsxWriter.sheetNames(bu), ["SLIK BadanHukum", "SLIK BadanHukum (2)"])
    }

    func testTypedValues() throws {
        let d = try doc()
        let data = try SLIKEngine.write(d)
        let parts = try ZipReader.entries(data)
        let sheet = String(decoding: parts["xl/worksheets/sheet1.xml"]!, as: UTF8.self)
        // Row 13 = first facility row (s0 = 11). Plafond D13 and Outstanding E13 are numbers, dates are serials.
        XCTAssertTrue(sheet.contains(#"<c r="D13" s=""#) && sheet.contains(#"t="n"><v>2000000</v>"#), "Plafond is a typed number")
        XCTAssertTrue(sheet.contains(#"t="n"><v>1000000</v>"#), "Outstanding is a typed number")
        let book = try XlsxReader.read(data)
        XCTAssertEqual(book.cells[0]["F13"], "0.105", "pricing is a fraction")
        XCTAssertEqual(book.cells[0]["I13"], "43862", "01 Februari 2020 as an Excel serial")
        XCTAssertEqual(book.cells[0]["K13"], "60")
        XCTAssertEqual(book.cells[0]["Q13"], "1", "page number")
        XCTAssertEqual(book.cells[0]["E14"], "SUM(E13:E13)", "total is a formula")
        XCTAssertEqual(book.cells[0]["M6"], "E14")
        XCTAssertEqual(book.cells[0]["B16"], "Cek Total Outstanding vs Baki Debet Ringkasan Fasilitas: Cocok")
    }

    func testFlagAndEditedFill() throws {
        var noAkad = F(); noAkad.akhir = nil; noAkad.awal = nil
        var d = try doc([I()], [noAkad, F()])
        d.facilities[1].outstanding = 123
        d.facilities[1].edited.insert(.outstanding)
        let book = try XlsxReader.read(try SLIKEngine.write(d))
        XCTAssertEqual(book.fills[0]["I13"], XlsxWriter.flagFill, "empty contract date stays highlighted")
        XCTAssertEqual(book.fills[0]["E14"], XlsxWriter.editedFill, "edited cell gets the edited fill")
        XCTAssertEqual(book.cells[0]["E14"], "123")
        XCTAssertNotEqual(book.fills[0]["E13"], XlsxWriter.editedFill)
    }

    func testFormulaInjectionIsStoredAsText() throws {
        var d = try doc()
        d.facilities[0].namaBank = "=HYPERLINK(\"http://x\",\"klik\")"
        d.facilities[0].kegunaan = "+1+1"
        d.facilities[0].jaminan = "@SUM(A1)"
        let data = try SLIKEngine.write(d)
        let sheet = String(decoding: try ZipReader.entries(data)["xl/worksheets/sheet1.xml"]!, as: UTF8.self)
        XCTAssertFalse(sheet.contains("<f>HYPERLINK"), "never written as a formula")
        let book = try XlsxReader.read(data)
        XCTAssertEqual(book.cells[0]["C13"], "=HYPERLINK(\"http://x\",\"klik\")", "kept verbatim as text")
        XCTAssertTrue(XlsxWriter.needsQuotePrefix("=A1"))
        XCTAssertTrue(XlsxWriter.needsQuotePrefix("-1+2"))
        XCTAssertFalse(XlsxWriter.needsQuotePrefix("-"), "a lone dash (Kol '-') is not a formula")
        let styles = String(decoding: try ZipReader.entries(data)["xl/styles.xml"]!, as: UTF8.self)
        XCTAssertTrue(styles.contains(#"quotePrefix="1""#))
    }

    func testJaminanUsesHorizontalColumnWidthWithoutWrapping() throws {
        var d = try doc()
        let jaminan = "Tanah ; NIB-001; Rumah ; SHM-002"
        d.facilities[0].jaminan = jaminan
        let sheet = XlsxWriter.layout(d)[0]
        XCTAssertGreaterThanOrEqual(sheet.widths["P"] ?? 0, Double(jaminan.count + 2))
        XCTAssertEqual(sheet.style(13, 16).align?.wrap, false)
    }

    func testReadBackDetectsDifference() throws {
        let d = try doc()
        let sheets = XlsxWriter.layout(d)
        let good = XlsxWriter.package(sheets)
        XCTAssertNoThrow(try XlsxWriter.verify(good, sheets: sheets))
        // A cell changed after packaging must fail the check.
        sheets[0].set(13, 3, .text("Bank Lain"))
        XCTAssertThrowsError(try XlsxWriter.verify(good, sheets: sheets)) {
            guard case EngineError.writeVerificationFailed = $0 else { return XCTFail("\($0)") }
        }
        // A damaged file must fail the check.
        var bad = good
        bad[bad.count / 2] ^= 0xFF
        XCTAssertThrowsError(try XlsxWriter.verify(bad, sheets: XlsxWriter.layout(d)))
    }

    func testNoActiveFacility() throws {
        var closed = F(); closed.kondisi = "Lunas"
        let d = try doc([I()], [closed])
        let book = try XlsxReader.read(try SLIKEngine.write(d))
        XCTAssertEqual(book.cells[0]["C13"], "Tidak ada fasilitas aktif")
        XCTAssertEqual(book.cells[0]["J8"], "-")
    }
}
