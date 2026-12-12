# RekapSLIK — Step 4 Swift proof of concept, variant B: result

This is a second, independent port, written in `poc/swift-b`. By accident, two sessions were started on the same
brief, and the first one is in `poc/swift`. I wrote this port separately and did not copy from `poc/swift`. Both ports
reach the same result, which makes the outcome more trustworthy.
No debtor data appears in this file.

## Environment

| | |
|---|---|
| Mac | Apple M4, 16 GB, macOS 15.7.7 |
| Swift | Apple Swift 6.1.2 (swiftlang-6.1.2.1.2), arm64-apple-macosx15.0 |
| Package | `poc/swift-b`, executable `rekapslik-poc`, macOS 14+, `swift build -c release` |
| PDF text | PDFium: RekapSLIK's own copy of the macOS slice from Rekap Rekening's `pdfium.xcframework` (pdfium-binaries chromium/8138). The licences are in `Vendor/`. |
| xlsx | Own small styled writer (`Xlsx.swift`). `ZipWriter.swift` (ZipWriter, ZipReader, CRC32) is copied as is from Rekap Rekening. |

## Results on the 6 samples

Each Swift workbook was compared cell by cell with the Python preview in `poc/output-preview`, using
`rekapslik-poc compare`. Values and formulas were compared on every sheet. The styling check covers each cell's number format, font,
fill, borders and alignment, plus merged ranges, column widths, row heights and gridlines.
Time is measured from reading the PDF to writing the xlsx file to disk. Build is release, each number is the median of 5 runs, and everything runs in one process.

| Sample | Pages | Sheets | Active facilities | Pengurus | Check vs Ringkasan | Differing cells | Style diffs | Median |
|---|---:|---:|---:|---:|---|---:|---:|---:|
| DARUL HIKAM (business) | 18 | 1 | 8 | 11 | Cocok | 0 | 0 | 203 ms |
| DEDEH R | 1 | 1 | 0 | 0 | – (no data, same as Python) | 0 | 0 | 3 ms |
| Harpinadi | 6 | 1 | 4 | 0 | Cocok | 0 | 0 | 61 ms |
| Jostian | 41 | 2 (2 identities) | 7 | 0 | Cocok | 0 | 0 | 433 ms |
| Purba Daru 01 | 6 | 1 | 0 | 0 | Cocok | 0 | 0 | 56 ms |
| RIDI RASMIN | 25 | 1 | 6 | 0 | Cocok | 1 | 0 | 254 ms |

- **Total:** 1 differing cell across 7 sheets. The sheet names, sheet count and file names (`RekapSLIK_<Nama>_2026-12-12.xlsx`) match on all 6 samples.
- **Speed:** the total of the medians is 1.01 s for 97 pages, about **10.4 ms per page**.
- **Where the time goes:** reading glyphs from PDFium takes about 83% (around 8.5 ms per page). Parsing takes about 1.4 ms per page and writing the xlsx takes 1–7 ms per file.
- **No 1000-page sample yet:** the largest sample is 41 pages. Assuming time grows in line with page count, a 1000-page iDeb would take about **10–11 s** in one process. This is an estimate, not a measurement.
  - The parser runs the whole-text regular expressions once each, so its time should grow in line with the text length.
  - PDFium allows only one thread per process. Reading pages in 2–4 helper processes could bring this down if needed.

## The one differing cell

The cell is in RIDI RASMIN, sheet `SLIK Individu`, cell D9 (Alamat), address 7 of 7.

- **What the PDF has:** the street text in that identity block wraps over four lines and reaches close to the Kelurahan column.
- **What Python did:** `pdftotext -layout`, which the Python preview used, put the Kelurahan value into the street line and left the Kelurahan slot empty. The result was text like "SUKA &lt;kelurahan&gt; MISKIN".
- **What Swift does:** it keeps the street in reading order and puts the Kelurahan in its own slot.
- **Outcome:** the address count (7) and the warning are the same in both. The difference comes from the text layer, not from the parsing rule, and the Swift value matches the PDF more closely.

The first port, `poc/swift`, has exactly the same single difference.

## What did not port cleanly

1. **The text layer is the main risk.** `fill.py` parses `pdftotext -layout` text, and this Mac has no pdftotext.
   `PDFText.swift` rebuilds equivalent text from PDFium character boxes:
   - one line per baseline, with a tolerance of half the font size;
   - a single space between words of the same cell, and at least two spaces before a new cell. A gap of 1.2 × the font size or more starts a new cell;
   - columns at x divided by 2 pt, so headers and values line up;
   - blank lines where the vertical gap is large (the same rule as poppler).

   With this text, the regular expressions in `fill.py` port unchanged.
   - **The 1.2 threshold was tuned on these samples.** On the samples, gaps inside a cell are at most 0.93 × the font size (for example "41 , 004/004" in a Pengurus address), and gaps between cells are at least 1.49 ×. With 0.6 ×, two Pengurus addresses lost their RT/RW part. With 1.5 ×, one Kelurahan merged into the street.
   - **This needs a regression set:** new iDeb layouts should be checked against a set of iDebs before release.
2. **Effective font size.** These iDebs were made with Qt. They declare a large font size (24–63) and scale it down with the text matrix. The size used is the font size times the matrix's vertical scale (about 6.6 pt for body text).
3. **PDFKit was rejected.** Apple PDFKit's `PDFPage.string` is not layout text. Also, `characterBounds(at:)` drifted out of step with the string on these PDFs, so columns could not be rebuilt from it. PDFium is the lower-risk choice, and Rekap Rekening already uses it.
4. **Regex engine.** Moving from Python `re` to `NSRegularExpression` needed four adjustments:
   - `useUnixLineSeparators`, because ICU otherwise treats the `\f` page break as a line end;
   - transparent, non-anchoring bounds for `search(text, pos)`;
   - helpers for Python slices with negative indices, and for `str.find`, `split()` and `re.split`;
   - UTF-16 offsets throughout.
5. **Number format.** Floats are written with 15 significant digits, as Excel stores them. With full precision, a rate of 12.79% gave 0.12789999999999999, while the Python preview has 0.1279.
6. **Error handling.** Where Python would stop with an error, Swift leaves the field empty or uses 0 instead. Examples are an unknown month name and an amount, rate or restructuring count that is not a number. No sample hits this.
7. **xlsx details.**
   - Strings are written inline (Python uses shared strings), which gives the same values.
   - Formula cells have no cached value (the same as openpyxl), and `fullCalcOnLoad` is set.
   - No theme part or document properties are written.
   - The files were checked by reading them back (ZIP + XML), but **not yet by opening them in Excel or Numbers**.
8. **Not measured:** the Python prototype's speed on this Mac, because pdftotext and openpyxl are not installed here.

## Files

- `Sources/RekapSLIKPoC/PDFText.swift`: PDFium glyphs → layout text.
- `Parser.swift`: port of `fill.py` `parse`.
- `Writer.swift`: port of `fill.py` `group_ids`/`write`.
- `Builder.swift`: port of `builder.py`.
- `Xlsx.swift`: styled xlsx model and writer.
- `Compare.swift`: xlsx reader and comparer.
- `Regex.swift`: Python `re` helpers.
- `ZipWriter.swift`: copied from Rekap Rekening.

## How to run

```bash
cd poc/swift-b
swift build -c release
.build/release/rekapslik-poc bench "<Rujukan folder>" ../swift-b-output 2026-12-12 5
.build/release/rekapslik-poc compare ../output-preview ../swift-b-output        # add -v for cell references
```

The commands print only counts, timings, file names and cell references, never debtor data. The output workbooks
are kept out of git by `.gitignore` (`*.xlsx`).
