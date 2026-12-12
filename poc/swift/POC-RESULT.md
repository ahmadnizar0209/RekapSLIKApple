# RekapSLIK — Step 4 Swift proof of concept: result

Goal: show that native Swift on macOS reproduces the approved Python prototype
(`poc/prototype-python`: `fill.py` parsing + rules, `builder.py` Excel layout) on the 6 sample iDeb PDFs,
and measure speed. No debtor data appears in this file.

## Environment

| | |
|---|---|
| Mac | Mac16,12 (MacBook Air), Apple M4 |
| macOS | 15.7.7 (24G720) |
| Swift | Apple Swift 6.1.2 (swiftlang-6.1.2.1.2), target arm64-apple-macosx15.0 |
| Package | `poc/swift`, CLI `rekapslik-poc`, macOS 14+, built with `swift build -c release` |
| PDF text | PDFium (RekapSLIK's own copy of the macOS slice used by Rekap Rekening, chromium/8138, MIT) |
| xlsx | own writer (`Xlsx.swift`) + ZIP writer copied from Rekap Rekening (`ZipWriter.swift`) |

## Results (6 samples)

Compared cell by cell (values and formulas, every sheet) against `poc/output-preview` with `tools/compare.py`.
Timing = PDF read + parse + xlsx export, release build, median of 5 runs, one process.

| Sample PDF | Pages | Sheets | Active facilities | Total check | Differing cells | Median time |
|---|---:|---:|---:|---|---:|---:|
| DARUL HIKAM | 18 | 1 (Badan Hukum) | 8 | Cocok | 0 | 231 ms |
| DEDEH R | 1 | 1 | 0 | – (no Ringkasan Baki Debet, same as Python) | 0 | 4 ms |
| Harpinadi | 6 | 1 | 4 | Cocok | 0 | 66 ms |
| Jostian | 41 | 2 (2 identities) | 7 | Cocok | 0 | 460 ms |
| Purba Daru 01 | 6 | 1 | 0 | Cocok | 0 | 137 ms |
| RIDI RASMIN | 25 | 1 | 6 | Cocok | 1 | 279 ms |

Total: **1 differing cell out of 7 sheets** (explained below). Sheet names and sheet count match on all 6.

Time split (median, ms): PDF read 2–352, layout text + parse 1–100, xlsx export 2–6.
Reading glyphs from PDFium is about 75% of the time (≈ 8.5 ms per page); the whole 41-page iDeb takes under half a second.

### 1000-page limit (no real sample yet)

There is no real 1000-page iDeb. As a stand-in, a synthetic 1000-page PDF was built on this Mac by
repeating the pages of the 41-page sample (23 MB file, kept only in a temporary folder and deleted after the
test). Its facility and total results mean nothing, because the facilities repeat (check = Selisih); it
measures speed and memory only:

| Synthetic PDF | Pages | Read | Layout + parse | Export | Total (median of 3) | Peak memory |
|---|---:|---:|---:|---:|---:|---:|
| 41-page sample × 25, cut at 1000 | 1000 | 6.9 s | 2.5 s | 0.13 s | **9.4 s** | 265 MB |

Time grows linearly with pages (≈ 9.4 ms per page, the same rate as the 41-page sample), and no step slows
down faster than that. A real 1000-page iDeb may have denser pages or other layouts, so this needs a recheck
when one is available. If 9 s is too slow, the next step is reading pages in parallel: PDFium needs one
document per thread.

**Styling** (`tools/stylecompare.py`): identical on all 7 sheets — per-cell font, fill, border, alignment and
number format, merged ranges, column widths, row heights, gridlines off, landscape fit-to-width page setup,
print area.

## The one differing cell

RIDI RASMIN, sheet `SLIK Individu`, cell D9 (Alamat), address 7 of 7. In that identity block the street
text is long and wraps into the Kelurahan column. `pdftotext -layout` (used to make the Python preview)
placed the Kelurahan word in the middle of the street text and left the Kelurahan slot empty; the Swift text
layer keeps the street in reading order and puts the Kelurahan in its own slot. The parsing rule is the same;
the difference comes from the text layer. Same number of addresses (7), same warning; the Swift value reads
more correctly. Making the Swift text layer copy this pdftotext quirk was not attempted (it would need
poppler's block/column algorithm).

## What did not port one to one

1. **Text layer (main risk).** The Python prototype parses `pdftotext -layout` text. Swift has no pdftotext, so
   `LayoutText.swift` rebuilds layout text from PDFium glyph boxes (one line per baseline, one space inside a
   phrase, two or more between columns, columns at a position proportional to x, blank lines for large vertical
   gaps). With that, the `fill.py` regular expressions port unchanged. It is tuned on these 6 samples only: a
   sweep of the column width shows the same result up to 3.0 pt per column and differences from 3.5 pt, so new
   iDeb layouts need a regression set (knobs `RK_CW`, `RK_MINPAD` environment variables, for testing only).
2. **PDFKit rejected.** Apple PDFKit `PDFPage.string` is not layout text, and `characterBounds(at:)` drifted out
   of step with the string after the first lines on these iDeb PDFs, so the PDFium reader (proven in Rekap
   Rekening) was used.
3. **Regex engine.** Python `re` → `NSRegularExpression` needed: `.useUnixLineSeparators` (ICU otherwise treats
   the page break `\f` as a line end), non-anchoring/transparent bounds for `pattern.search(text, pos)`, and a
   helper for Python slices with negative indices (`l1[c0-2:c1-1]` when a header is missing).
4. **Error handling.** Where Python would raise (unknown month name, non-numeric amount, rate or
   restructuring count) Swift returns empty/0 instead. No sample hits this.
5. **xlsx details.** Colours are written with alpha `00` and the default font with theme colour 1, as openpyxl
   does. Formula cells (Total, Total Outstanding) have no cached value, as with openpyxl; `fullCalcOnLoad` is set.
   No theme part or docProps are written. The files were checked by parsing them back (zip + XML), not yet by
   opening them in Excel.
6. **Not measured:** the Python prototype's speed on this Mac (pdftotext and openpyxl are not installed here).

## How to run

```bash
cd poc/swift
swift build -c release
.build/release/rekapslik-poc --out ../swift-output --date 2026-12-12 --runs 5 "<path>/DARUL HIKAM.pdf" ...
python3 tools/compare.py ../output-preview ../swift-output        # values, prints cell refs only
python3 tools/stylecompare.py ../output-preview ../swift-output   # styling
```

`--date` defaults to today; it was set to the preview's date so file names match. The CLI prints counts and
timings only. `--text <pdf>` prints the rebuilt layout text for debugging (contains debtor data — keep local).
`tools/*.py` use the Python standard library only.

## Files

`Sources/rekapslik-poc/`: `PDFiumText.swift` (glyphs, adapted from Rekap Rekening's in-process reader),
`LayoutText.swift` (layout text), `Regex.swift` (Python-compatible helpers), `Parser.swift` (`parse`,
`group_ids`), `Builder.swift` (`build`, `write`), `Xlsx.swift` (styled xlsx writer), `ZipWriter.swift` (copied),
`main.swift` (CLI). `Vendor/`: `pdfium.xcframework` (macOS slice only) and its licence.
