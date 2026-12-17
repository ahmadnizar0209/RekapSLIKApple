// Value parsers, layout rebuilding, word joining and the classifier, on fictitious fixtures only.
import XCTest
@testable import SLIKEngine

final class ParsingTests: XCTestCase {

    func testAmounts() {
        XCTAssertEqual(ValueParsers.amount("Rp 40.000.000,00"), Decimal(40_000_000))
        XCTAssertEqual(ValueParsers.amount("40.000.000,50"), Decimal(string: "40000000.50"))
        XCTAssertEqual(ValueParsers.amount("Rp 0,00"), Decimal(0))
        XCTAssertEqual(ValueParsers.amount("1.234"), Decimal(1234))
        XCTAssertNil(ValueParsers.amount(""), "empty is blank, not 0")
        XCTAssertNil(ValueParsers.amount("Rp"), "Rp alone is blank, not 0")
        XCTAssertNil(ValueParsers.amount("Rp 12a.000,00"), "unreadable is blank, not 0")
        XCTAssertNil(ValueParsers.amount("1,2,3"))
    }

    func testPercentages() {
        XCTAssertEqual(ValueParsers.percent("9,06 %")!, 0.0906, accuracy: 1e-12)
        XCTAssertEqual(ValueParsers.percent("10.5")!, 0.105, accuracy: 1e-12)
        XCTAssertEqual(ValueParsers.percent("21 %")!, 0.21, accuracy: 1e-12)
        XCTAssertNil(ValueParsers.percent(""))
        XCTAssertNil(ValueParsers.percent("n/a %"))
    }

    func testDates() {
        let d = ValueParsers.utc.date(from: DateComponents(year: 2015, month: 6, day: 27))!
        XCTAssertEqual(ValueParsers.iDebDate("27 Juni 2015"), d)
        XCTAssertEqual(ValueParsers.date("27-06-2015"), d)
        XCTAssertEqual(ValueParsers.date("27/06/2015"), d)
        XCTAssertEqual(ValueParsers.date(" 27 Juni 2015 "), d)
        XCTAssertNil(ValueParsers.iDebDate("27 June 2015"), "English month is not an iDeb date")
        XCTAssertNil(ValueParsers.date("31-02-2015"), "impossible date")
        XCTAssertNil(ValueParsers.date(""))
        XCTAssertEqual(ValueParsers.iDebString(d), "27 Juni 2015")
        XCTAssertEqual(ValueParsers.formString(d), "27-06-2015")
    }

    func testNormalisation() {
        XCTAssertEqual(ValueParsers.normalisedName("Budi  Contoh, S.E."), ValueParsers.normalisedName("BUDI CONTOH SE"))
        XCTAssertEqual(ValueParsers.normalisedAddress("Jl. Contoh No. 01, RT 002"), ValueParsers.normalisedAddress("JL CONTOH NO 1 RT 2"))
        XCTAssertEqual(ValueParsers.reportedNPWP("000000000000000"), "")
        XCTAssertEqual(ValueParsers.reportedNPWP("012345678901234"), "012345678901234")
        XCTAssertEqual(ValueParsers.normalisedLender("  Bank   Contoh "), "bank contoh")
    }

    func testFieldReader() {
        let b = "Kondisi      Fasilitas Aktif      Plafon   Rp 1.000,00\nTanggal Akad Akhir   bukan tanggal\n" as NSString
        XCTAssertEqual(ValueParsers.field(b, "Kondisi"), "Fasilitas Aktif")
        XCTAssertEqual(ValueParsers.field(b, "Plafon"), "Rp 1.000,00")
        XCTAssertEqual(ValueParsers.field(b, "Tanggal Akad Akhir", date: true), "", "non-date is dropped for a date field")
        XCTAssertEqual(ValueParsers.field(b, "Tidak Ada"), "")
    }

    // MARK: layout

    /// Glyphs of a word starting at x, 5 pt per character, 10 pt high, on baseline y.
    func word(_ s: String, x: Double, y: Double, advance: Double = 5, gap: Double = 0) -> [Glyph] {
        s.unicodeScalars.enumerated().map { i, c in
            let x0 = x + Double(i) * (advance + gap)
            return Glyph(scalar: c.value, x0: x0, x1: x0 + advance, top: y - 8, bottom: y + 2, baseline: y, size: 10)
        }
    }

    func testLayoutColumnsAndSpaces() {
        // "Kondisi" at the margin, value far right -> column gap (2+ spaces); "Fasilitas Aktif" one space.
        var g = word("Kondisi", x: 36, y: 100)
        g += word("Fasilitas", x: 200, y: 100) + word("Aktif", x: 200 + 9 * 5 + 4, y: 100)
        g += word("Plafon", x: 36, y: 112)
        let text = LayoutRebuilder.render([PageGlyphs(width: 612, height: 792, glyphs: g)])
        let lines = text.components(separatedBy: "\n")
        XCTAssertTrue(lines[0].hasPrefix("Kondisi  "), "column gap is two or more spaces")
        XCTAssertTrue(lines[0].hasSuffix("Fasilitas Aktif"), "words in one phrase get one space")
        XCTAssertEqual(lines[1], "Plafon")
        XCTAssertTrue(text.hasSuffix("\u{0C}"), "pages end with a form feed")
    }

    func testSplitWordIsJoined() {
        // "Operat or": the PDF draws the word in two runs with a tiny gap (below joinGap x height).
        let g = word("Operat", x: 36, y: 100) + word("or", x: 36 + 6 * 5 + 1.0, y: 100)
        let text = LayoutRebuilder.render([PageGlyphs(width: 612, height: 792, glyphs: g)])
        XCTAssertEqual(text.components(separatedBy: "\n")[0], "Operator")
    }

    func testBlankLineForLargeGapAndAlignedColumns() {
        let g = word("Alamat", x: 36, y: 100) + word("Kelurahan", x: 160, y: 100)
            + word("JL", x: 36, y: 112) + word("SUKA", x: 160, y: 112)
            + word("Pekerjaan", x: 36, y: 160)
        let lines = LayoutRebuilder.render([PageGlyphs(width: 612, height: 792, glyphs: g)]).components(separatedBy: "\n")
        XCTAssertEqual(lines[0].py_find("Kelurahan"), lines[1].py_find("SUKA"), "header and value line up")
        XCTAssertEqual(lines[2], "", "large vertical gap becomes a blank line")
    }

    // MARK: classifier

    func testClassifier() throws {
        let ind = Fixtures.individuText([Fixtures.FIdentity()], [Fixtures.FFacility()])
        XCTAssertEqual(try DocumentClassifier.classify(text: ind, pages: []).debtorType, .individu)
        let bu = Fixtures.individuText([], [], ringkasan: nil, business: true)
        XCTAssertEqual(try DocumentClassifier.classify(text: bu, pages: []).debtorType, .badanUsaha)
        XCTAssertThrowsError(try DocumentClassifier.classify(text: "Laporan keuangan\nNeraca\n", pages: [])) {
            XCTAssertEqual($0 as? EngineError, .notIDeb)
        }
        // iDeb header and facility sections, but no identity block the parsers know: unknown layout.
        var unknown = Fixtures.individuText([], [Fixtures.FFacility()])
        unknown = unknown.replacingOccurrences(of: "NIK /", with: "NOMOR")
        XCTAssertThrowsError(try DocumentClassifier.classify(text: unknown, pages: [])) {
            XCTAssertEqual($0 as? EngineError, .unknownLayout)
        }
        XCTAssertEqual(DocumentClassifier.format(of: PageGlyphs(width: 612, height: 792, glyphs: [])), .letter2022)
        XCTAssertEqual(DocumentClassifier.format(of: PageGlyphs(width: 842, height: 595, glyphs: [])), .a4)
        XCTAssertEqual(DocumentClassifier.format(of: nil), .other)
    }

    func testIdentityAndFacilityParsing() throws {
        var f = Fixtures.FFacility()
        f.akhir = nil
        let text = Fixtures.individuText([Fixtures.FIdentity()], [f, Fixtures.FFacility()])
        let ids = IdentityParser.parse(text, business: false)
        XCTAssertEqual(ids.debtorName, "BUDI CONTOH")
        XCTAssertEqual(ids.blocks.count, 1)
        XCTAssertEqual(ids.blocks[0].nik, "3200000000000001")
        XCTAssertEqual(ids.blocks[0].pelapor, "Bank Contoh")
        XCTAssertEqual(ids.blocks[0].alamat, "JL CONTOH NO 1, SUKAMAJU, CIBEUNYING, KOTA CONTOH, 40123")
        let facs = try FacilityParser.parse(text)
        XCTAssertEqual(facs.records.count, 2)
        let r = facs.records[0]
        XCTAssertEqual(r.bank, "Bank Contoh")
        XCTAssertEqual(r.bakiDebet, Decimal(1_000_000))
        XCTAssertEqual(r.plafon, Decimal(2_000_000))
        XCTAssertEqual(r.pricing!, 0.105, accuracy: 1e-12)
        XCTAssertEqual(r.akad, ValueParsers.iDebDate("01 Januari 2020"), "Akad Awal is the fallback")
        XCTAssertEqual(r.tenor, 60)
        XCTAssertEqual(r.kolTerburuk, 2)
        XCTAssertEqual(r.kolTerkini, 1)
        XCTAssertEqual(r.restrukturisasi, "Tidak")
        XCTAssertFalse(r.akadEmpty)
        XCTAssertEqual(facs.records[1].akad, ValueParsers.iDebDate("01 Februari 2020"), "Akad Akhir first")
        XCTAssertEqual(facs.ringkasan, Decimal(1_000_000))
    }

    /// Current iDeb PDFs indent section headings; indentation must not hide every facility.
    func testIndentedFacilitySectionHeadings() throws {
        let original = Fixtures.individuText([Fixtures.FIdentity()], [Fixtures.FFacility()])
        let text = original.replacingOccurrences(of: "\nKredit/Pembiayaan\n", with: "\n  Kredit/Pembiayaan\n")
        let doc = try SLIKEngine.document(fromLayoutText: text, chosen: .individu)
        XCTAssertEqual(doc.facilities.count, 1)
        XCTAssertEqual(doc.facilities.first?.outstanding, Decimal(1_000_000))
    }

    func testMultiPartFooterIsDetected() {
        let a = DocumentClassifier.multiPart("Halaman 3 dari 9      Bagian ke 1 dari 2")
        XCTAssertEqual(a?.part, 1)
        XCTAssertEqual(a?.of, 2)
        let b = DocumentClassifier.multiPart("BAGIAN KE 12 DARI 12")
        XCTAssertEqual(b?.part, 12)
        XCTAssertEqual(b?.of, 12)
        XCTAssertNil(DocumentClassifier.multiPart("Halaman 1 dari 2"), "a page counter is not a part")
        XCTAssertNil(DocumentClassifier.multiPart("bagian ke 123 dari 5"), "1-2 digit numbers only")
        XCTAssertNil(DocumentClassifier.multiPart("bagian ke 3 dari 2"), "part after the last one is ignored")
        XCTAssertNil(DocumentClassifier.multiPart("subbagian ke 1 dari 2"))
    }

    func testMultiPartIDebIsMarkedAndFooterStaysOutOfJaminan() throws {
        let pad = Fixtures.pad
        var first = Fixtures.FFacility(); first.page = 1
        var second = Fixtures.FFacility(); second.page = 3
        var text = Fixtures.individuText([Fixtures.FIdentity()], [first, second], ringkasan: "Rp 2.000.000,00")
        let footer = pad([("Halaman 1 dari 3", 0), ("bagian ke 2 dari 3", 60)]) + "\n"
        var agunan = "Agunan\n"
        agunan += pad([("Jenis Agunan", 5), ("Nilai Agunan", 45), ("Tanggal Update", 75)]) + "\n"
        agunan += pad([("Tanah", 5), ("Rp 1.000.000,00", 45), ("01 Januari 2026", 75)]) + "\n"
        agunan += pad([("Nomor Agunan", 0), ("A-1", 30), ("Bukti Kepemilikan", 55), ("NIB-001", 80)]) + "\n"
        agunan += footer + "\u{0C}"
        agunan += pad([("Jenis Agunan", 5), ("Nilai Agunan", 45), ("Tanggal Update", 75)]) + "\n"
        agunan += pad([("Rumah", 5), ("Rp 2.000.000,00", 45), ("01 Januari 2026", 75)]) + "\n"
        agunan += pad([("Nomor Agunan", 0), ("A-2", 30), ("Bukti Kepemilikan", 55), ("SHM-002", 80)]) + "\n"
        agunan += "Penjamin\n\n"
        text = text.replacingOccurrences(of: "Agunan\nTidak ada\n\n", with: agunan, options: [], range: text.range(of: "Agunan\nTidak ada\n\n"))

        let doc = try SLIKEngine.document(fromLayoutText: text, chosen: .individu)
        XCTAssertTrue(doc.source.isMultiPart)
        XCTAssertEqual(doc.source.part, 2)
        XCTAssertEqual(doc.source.partCount, 3)
        XCTAssertEqual(doc.facilities[0].jaminan, "Tanah ; NIB-001; Rumah ; SHM-002", "the part footer must not reach Jaminan")
    }

    func testSingleFileIDebIsNotMultiPart() throws {
        let text = Fixtures.individuText([Fixtures.FIdentity()], [Fixtures.FFacility()])
        let doc = try SLIKEngine.document(fromLayoutText: text, chosen: .individu)
        XCTAssertFalse(doc.source.isMultiPart)
        XCTAssertNil(doc.source.partCount)
        let oneOfOne = try SLIKEngine.document(fromLayoutText: text + "bagian ke 1 dari 1\n", chosen: .individu)
        XCTAssertFalse(oneOfOne.source.isMultiPart, "1 of 1 is a complete iDeb")
    }

    func testMultiPageCollateralIsMappedAndFormattedOnOneLine() throws {
        let pad = Fixtures.pad
        var first = Fixtures.FFacility(); first.page = 1
        var second = Fixtures.FFacility(); second.page = 3
        var text = Fixtures.individuText([Fixtures.FIdentity()], [first, second], ringkasan: "Rp 2.000.000,00")
        var agunan = "Agunan\n"
        agunan += pad([("Jenis Agunan", 5), ("Nilai Agunan", 45), ("Tanggal Update", 75)]) + "\n"
        agunan += pad([("Tanah", 5), ("Rp 1.000.000,00", 45), ("01 Januari 2026", 75)]) + "\n"
        agunan += pad([("Nomor Agunan", 0), ("A-1", 30), ("Bukti Kepemilikan", 55), ("NIB-001", 80)]) + "\n"
        agunan += "\u{0C}"
        agunan += pad([("Jenis Agunan", 5), ("Nilai Agunan", 45), ("Tanggal Update", 75)]) + "\n"
        agunan += pad([("Rumah", 5), ("Rp 2.000.000,00", 45), ("01 Januari 2026", 75)]) + "\n"
        agunan += pad([("Nomor Agunan", 0), ("A-2", 30), ("Bukti Kepemilikan", 55), ("SHM-002", 80)]) + "\n"
        agunan += pad([("Jenis Agunan", 5), ("Nilai Agunan", 45), ("Tanggal Update", 75)]) + "\n"
        agunan += pad([("Tanah", 5), ("Rp 1.000.000,00", 45), ("01 Januari 2026", 75)]) + "\n"
        agunan += pad([("Nomor Agunan", 0), ("A-1", 30), ("Bukti Kepemilikan", 55), ("DUPLIKAT", 80)]) + "\n"
        agunan += "Penjamin\n\n"
        text = text.replacingOccurrences(of: "Agunan\nTidak ada\n\n", with: agunan, options: [], range: text.range(of: "Agunan\nTidak ada\n\n"))

        let doc = try SLIKEngine.document(fromLayoutText: text, chosen: .individu)
        XCTAssertEqual(doc.facilities.count, 2)
        XCTAssertEqual(doc.facilities[0].jaminan, "Tanah ; NIB-001; Rumah ; SHM-002")
        XCTAssertNil(doc.facilities[1].jaminan, "collateral must not leak into the next facility")
    }

    func testUnreadableValueIsBlankAndFlagged() throws {
        var f = Fixtures.FFacility()
        f.plafon = "Rp 2.0x0.000,00"
        f.frek = "dua"
        let text = Fixtures.individuText([Fixtures.FIdentity()], [f])
        let r = try FacilityParser.parse(text).records[0]
        XCTAssertNil(r.plafon, "unreadable amount is blank, never 0")
        XCTAssertNil(r.restrukturKe, "unreadable count is blank, never 0")
        XCTAssertTrue(r.unreadable)
    }

    /// "Garansi Yang Diberikan" blocks (fictitious): Nominal is the outstanding, empty sections and closed
    /// guarantees add nothing, and an empty Kredit/Pembiayaan section does not borrow the guarantee's fields.
    func testGuaranteeBlocks() throws {
        let pad = Fixtures.pad
        func garansi(_ bank: String, _ nominal: String, _ kondisi: String) -> String {
            var b = "Garansi Yang Diberikan\n\n"
            b += pad([("Nama LJK", 5), ("Cabang", 40), ("Nominal", 70)]) + "\n"
            b += pad([(bank, 5), ("Cabang Utama", 40), (nominal, 70)]) + "\n\n"
            b += pad([("Agt 24", 30), ("Sep 24", 40)]) + "\n"
            b += pad([("1", 32), ("2", 42)]) + "\n"
            b += "        Kualitas\n\n"
            b += pad([("No Rekening", 0), ("Kualitas", 50), ("1 - Lancar", 70)]) + "\n"
            b += pad([("Jenis Garansi", 0), ("Performance Bonds", 30), ("Valuta", 50), ("IDR", 70)]) + "\n"
            b += pad([("Tanggal Diterbitkan", 0), ("01 Januari 2024", 30), ("Plafon", 50), ("Rp 5.000.000,00", 70)]) + "\n"
            b += pad([("Tanggal Jatuh Tempo", 0), ("01 Januari 2026", 30), ("Tujuan Garansi", 50), ("Lainnya", 70)]) + "\n"
            b += pad([("Tanggal Akad Awal", 0), ("01 Januari 2024", 30)]) + "\n"
            b += pad([("Tanggal Akad Akhir", 0), ("01 Februari 2024", 30), ("Kondisi", 50), (kondisi, 70)]) + "\n"
            b += "Keterangan\n\nAgunan\n\nPenjamin\n\n"
            return b
        }
        var text = Fixtures.individuText([Fixtures.FIdentity()], [], ringkasan: "Rp 3.000.000,00")
        text = String(text.dropLast())   // reopen the last page
        text += "Kredit/Pembiayaan\n\nIrrecovable L/C\n\n"
        text += garansi("002 - Bank Contoh", "Rp 0,00", "Lunas")
        text += garansi("003 - Bank Lain", "Rp 3.000.000,00", "Fasilitas Aktif")
        text += "Surat Berharga\n\nFasilitas Lain\n\u{0C}"
        let doc = try SLIKEngine.document(fromLayoutText: text, chosen: .individu)
        XCTAssertEqual(doc.facilities.count, 1)
        let f = try XCTUnwrap(doc.facilities.first)
        XCTAssertEqual(f.namaBank, "Bank Lain")
        XCTAssertEqual(f.outstanding, Decimal(3_000_000))
        XCTAssertEqual(f.plafond, Decimal(5_000_000))
        XCTAssertEqual(f.jenisFasilitas, "Garansi Yang Diberikan - Performance Bonds")
        XCTAssertEqual(f.kegunaan, "Lainnya")
        XCTAssertNil(f.pricing)
        XCTAssertEqual(f.tenor, 24)
        XCTAssertEqual(f.kolTerburuk, 2)
        XCTAssertEqual(f.kolTerkini, 1)
        XCTAssertEqual(f.flagRestrukturisasi, "Tidak")
        XCTAssertEqual(f.tanggalAkadTermuda, ValueParsers.iDebDate("01 Februari 2024"))
        XCTAssertTrue(f.flags.isEmpty)
        XCTAssertEqual(CheckEngine.check(doc).sumOutstanding, doc.ringkasan)
    }

    func testGlyphCodecRoundTrip() throws {
        let pages = [PageGlyphs(width: 612, height: 792, glyphs: word("Kondisi", x: 36.123456789, y: 100.5)),
                     PageGlyphs(width: 595, height: 842, glyphs: [])]
        XCTAssertEqual(try GlyphCodec.decode(GlyphCodec.encode(pages)), pages)
        XCTAssertThrowsError(try GlyphCodec.decode(Data([1, 0, 0])))
    }
}
