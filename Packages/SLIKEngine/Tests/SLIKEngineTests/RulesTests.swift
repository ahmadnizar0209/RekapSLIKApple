// Identity rule D3-3, merge, column rules, total check and flags (fictitious data only).
import XCTest
@testable import SLIKEngine

final class RulesTests: XCTestCase {
    typealias I = Fixtures.FIdentity
    typealias F = Fixtures.FFacility

    func block(_ nama: String = "BUDI CONTOH", nik: String = "3200000000000001", npwp: String = "",
               dob: String = "01 Januari 1980", pelapor: String = "Bank A", alamat: String = "JL A NO 1") -> IdentityBlock {
        var b = IdentityBlock()
        b.nama = nama; b.nik = nik; b.npwp = npwp; b.tanggal = dob; b.pelapor = pelapor; b.alamat = alamat
        return b
    }

    // MARK: D3-3

    func testSameIdentityIgnoresCaseSpacesPunctuationAndAddress() {
        let g = IdentityGrouper.group([block(), block("Budi  Contoh.", pelapor: "Bank B", alamat: "JL B NO 2"),
                                       block(alamat: "Jl. A No. 01")], type: .individu)
        XCTAssertEqual(g.count, 1)
        XCTAssertEqual(g[0].alamats.count, 2, "two distinct addresses listed; the re-spelled one is not repeated")
        XCTAssertEqual(g[0].pelapors, ["bank a", "bank b"])
    }

    func testDifferentNameNIKOrDOBSplits() {
        XCTAssertEqual(IdentityGrouper.group([block(), block("BUDI CONTOHA")], type: .individu).count, 2)
        XCTAssertEqual(IdentityGrouper.group([block(), block(nik: "3200000000000002")], type: .individu).count, 2)
        XCTAssertEqual(IdentityGrouper.group([block(), block(dob: "02 Januari 1980")], type: .individu).count, 2)
    }

    func testNPWPRule() {
        // Blank NPWP never splits; two different reported NPWPs split.
        XCTAssertEqual(IdentityGrouper.group([block(npwp: "011111111111111"), block(npwp: "")], type: .individu).count, 1)
        XCTAssertEqual(IdentityGrouper.group([block(npwp: "011111111111111"), block(npwp: "022222222222222")], type: .individu).count, 2)
        // All-zero NPWP is "not reported" (parser maps it to blank).
        let text = Fixtures.individuText([I(npwp: "000000000000000"), I(npwp: "011111111111111", pelapor: "Bank Lain")], [])
        let ids = IdentityParser.parse(text, business: false)
        XCTAssertEqual(ids.blocks[0].npwp, "")
        let g = IdentityGrouper.group(ids.blocks, type: .individu)
        XCTAssertEqual(g.count, 1)
        XCTAssertEqual(g[0].npwps, ["011111111111111"])
    }

    func testBusinessGroupsByNPWPAndNeverEmpty() {
        var a = IdentityBlock(); a.npwp = "011111111111111"
        var b = IdentityBlock(); b.npwp = "011111111111111"
        var c = IdentityBlock(); c.npwp = "022222222222222"
        XCTAssertEqual(IdentityGrouper.group([a, b, c], type: .badanUsaha).count, 2)
        XCTAssertEqual(IdentityGrouper.group([], type: .individu).count, 1, "an iDeb without identity blocks still has one sheet")
    }

    // MARK: facilities, merge, rules

    func twoIdentityDocument() throws -> RekapDocument {
        let ids = [I(), I(nama: "BUDI CONTOH", nik: "3200000000000009", pelapor: "Bank Lain")]
        var f2 = F(); f2.code = "003"; f2.bank = "Bank Lain"; f2.baki = "Rp 500.000,00"; f2.frek = "2"; f2.kols = [1, 3, 1]
        var closed = F(); closed.kondisi = "Lunas"
        let text = Fixtures.individuText(ids, [F(), f2, closed], ringkasan: "Rp 1.500.000,00")
        return try SLIKEngine.document(fromLayoutText: text, chosen: .individu)
    }

    func testActiveFilterOwnerAndSummary() throws {
        let d = try twoIdentityDocument()
        XCTAssertEqual(d.identities.count, 2)
        XCTAssertEqual(d.facilities.count, 2, "closed facility is filtered out")
        XCTAssertEqual(d.facilities.map(\.identityIndex), [0, 1], "facility assigned by its lender")
        let s1 = d.summary(of: 1)
        XCTAssertEqual(s1.jumlahKreditur, 1)
        XCTAssertEqual(s1.totalOutstanding, Decimal(500_000))
        XCTAssertEqual(s1.kolTerburuk, 3)
        XCTAssertTrue(s1.restrukturisasi)
        XCTAssertEqual(d.facilities[1].restrukturKe, 2)
        XCTAssertEqual(d.check.status, .cocok)
        XCTAssertEqual(d.check.sumOutstanding, Decimal(1_500_000))
    }

    func testRequestedFacilityConditionsAreIncluded() throws {
        var active = F(); active.kondisi = "Fasilitas Aktif"
        var writtenOff = F(); writtenOff.kondisi = "Hapus Buku"
        var bookedOff = F(); bookedOff.kondisi = "Dihapusbukukan"
        var english = F(); english.kondisi = "WRITE-OFF"
        var uncollectible = F(); uncollectible.kondisi = "hapus tagih"
        var closed = F(); closed.kondisi = "Lunas"
        let text = Fixtures.individuText([I()], [active, writtenOff, bookedOff, english, uncollectible, closed],
                                         ringkasan: "Rp 5.000.000,00")
        let doc = try SLIKEngine.document(fromLayoutText: text, chosen: .individu)
        XCTAssertEqual(doc.facilities.count, 5)
        XCTAssertEqual(doc.check.status, .cocok)
    }

    func testCurrentOrHistoricalKol5IsIncludedRegardlessOfCondition() throws {
        func record(current: Int, worst: Int) -> FacilityRecord {
            FacilityRecord(page: 1, bank: "Bank Contoh", bakiDebet: 1_000_000, kondisi: "Lunas",
                           plafon: 2_000_000, pricing: nil, kegunaan: "", jenis: "Kredit/Pembiayaan",
                           akad: nil, jatuhTempo: nil, tenor: nil, kolTerburuk: worst, kolTerkini: current,
                           restrukturisasi: "Tidak", restrukturKe: 0, jaminan: nil, akadEmpty: false,
                           unreadable: false, unusual: false)
        }
        let currentKol5 = record(current: 5, worst: 1)
        let historicalKol5 = record(current: 1, worst: 5)
        let closedWithoutKol5 = record(current: 1, worst: 2)

        XCTAssertTrue(RulesEngine.includes(currentKol5))
        XCTAssertTrue(RulesEngine.includes(historicalKol5))
        XCTAssertFalse(RulesEngine.includes(closedWithoutKol5))
        let included = RulesEngine.facilities(from: [currentKol5, historicalKol5, closedWithoutKol5], identities: [])
        XCTAssertEqual(included.count, 2)
        XCTAssertEqual(included.map(\.kolTerkini), [5, 1])
        XCTAssertEqual(included.map(\.kolTerburuk), [1, 5])
    }

    func testMergeRecomputesTotals() throws {
        let d = try twoIdentityDocument()
        let m = SLIKEngine.merge(d, 0, 1)
        XCTAssertEqual(m.identities.count, 1)
        XCTAssertEqual(Set(m.facilities.map(\.identityIndex)), [0])
        let s = m.summary(of: 0)
        XCTAssertEqual(s.jumlahKreditur, 2)
        XCTAssertEqual(s.totalOutstanding, Decimal(1_500_000))
        XCTAssertEqual(s.kolTerburuk, 3)
        XCTAssertEqual(m.identities[0].pelapors, ["bank contoh", "bank lain"])
        XCTAssertEqual(XlsxWriter.sheetNames(m), ["SLIK Individu"])
        XCTAssertEqual(SLIKEngine.merge(d, 1, 1), d, "merging an identity with itself changes nothing")
    }

    func testCheckSelisihAndNotAvailable() throws {
        let sel = try SLIKEngine.document(fromLayoutText: Fixtures.individuText([I()], [F()], ringkasan: "Rp 999.000,00"), chosen: .individu)
        XCTAssertEqual(sel.check.status, .selisih)
        XCTAssertEqual(sel.check.difference, Decimal(1_000))
        let na = try SLIKEngine.document(fromLayoutText: Fixtures.individuText([I()], [F()], ringkasan: nil), chosen: .individu)
        XCTAssertEqual(na.check.status, .notAvailable)
        XCTAssertEqual(na.check.excelWord, "-")
    }

    func testFlags() throws {
        var noAkad = F(); noAkad.akhir = nil; noAkad.awal = nil
        var unusual = F(); unusual.mulai = "01 Januari 2026"; unusual.jt = "01 Januari 2025"
        var orphan = F(); orphan.code = "009"; orphan.bank = "Bank Tanpa Identitas"
        let ids = [I(), I(nik: "3200000000000009", pelapor: "Bank Lain")]
        let d = try SLIKEngine.document(fromLayoutText: Fixtures.individuText(ids, [noAkad, unusual, orphan]), chosen: .individu)
        XCTAssertEqual(d.facilities[0].flags, [.akadEmpty])
        XCTAssertNil(d.facilities[0].tanggalAkadTermuda)
        XCTAssertEqual(d.facilities[1].flags, [.unusual], "negative tenor looks unusual")
        XCTAssertEqual(d.facilities[2].flags, [.noIdentity])
        XCTAssertEqual(d.facilities[2].identityIndex, 0, "unmatched facility goes to the first sheet")
        XCTAssertEqual(d.openFlagCount, 3)
        var checked = d
        checked.facilities[0].checked = true
        XCTAssertEqual(checked.openFlagCount, 2, "Tandai sudah dicek removes the row from the count")
        XCTAssertEqual(checked.facilities[0].flags, [.akadEmpty], "the reason stays visible")
        XCTAssertEqual(CheckEngine.messageID(for: .akadEmpty), "M-313")
        XCTAssertEqual(CheckEngine.warningLines(d, identity: 1).count, 1)
        XCTAssertTrue(CheckEngine.warningLines(d, identity: 1)[0].contains("2 identitas"))
    }

    func testTenorRule() {
        let a = ValueParsers.iDebDate("31 Januari 2020"), b = ValueParsers.iDebDate("01 Februari 2025")
        XCTAssertEqual(RulesEngine.tenor(from: a, to: b), 61, "whole months by calendar month, day ignored")
        XCTAssertNil(RulesEngine.tenor(from: nil, to: b))
    }
}
