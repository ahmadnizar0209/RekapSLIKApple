import Foundation

// rekapslik-poc: Step 4 proof of concept. Reads iDeb PDFs with PDFium, parses them with a port of
// prototype-python/fill.py and writes the workbook laid out by a port of builder.py.
// Prints counts, file names and timings only: no debtor data on the console.

let args = CommandLine.arguments
func usage() -> Never {
    print("""
    usage:
      rekapslik-poc dump <pdf> <out.txt>                       layout text of one PDF
      rekapslik-poc run <pdf-dir> <out-dir> <yyyy-mm-dd>       convert every PDF in a folder
      rekapslik-poc bench <pdf-dir> <out-dir> <yyyy-mm-dd> <n> as run, n times per file; median ms
      rekapslik-poc compare <python-dir> <swift-dir> [-v]      cell-by-cell comparison of same-named .xlsx
    """)
    exit(2)
}

func pdfs(in dir: String) -> [String] {
    let names = (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []
    // Only the iDeb samples: skip the SLIK data-structure manual kept in the same folder.
    return names.filter { $0.lowercased().hasSuffix(".pdf") && !$0.hasPrefix("Struktur Data") }.sorted()
}

struct Converted { var file: String; var result: Writer.Result; var pages: Int; var ms: Double; var phases: [Double] }

func convert(_ pdf: String, outDir: String, day: String) throws -> Converted {
    let t0 = DispatchTime.now().uptimeNanoseconds
    func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
    let text = try PDFText.layoutText(path: pdf)
    let t1 = now()
    let d = Parser.parse(text)
    let t2 = now()
    let (wb, res) = Writer.workbook(d)
    let base = ((pdf as NSString).lastPathComponent as NSString).deletingPathExtension
    let file = "RekapSLIK_\(Writer.safeName(d, fallback: base))_\(day).xlsx"
    try wb.data().write(to: URL(fileURLWithPath: (outDir as NSString).appendingPathComponent(file)))
    let t3 = now()
    let ms = Double(t3 - t0) / 1e6
    return Converted(file: file, result: res, pages: text.components(separatedBy: "\u{0C}").count - 1, ms: ms,
                     phases: [Double(t1 - t0) / 1e6, Double(t2 - t1) / 1e6, Double(t3 - t2) / 1e6])
}

guard args.count >= 2 else { usage() }
switch args[1] {
case "dump":
    guard args.count == 4 else { usage() }
    try PDFText.layoutText(path: args[2]).write(toFile: args[3], atomically: true, encoding: .utf8)

case "run", "bench":
    guard args.count >= 5 else { usage() }
    let (src, dst, day) = (args[2], args[3], args[4])
    let runs = args[1] == "bench" ? Int(args.count > 5 ? args[5] : "5")! : 1
    try FileManager.default.createDirectory(atPath: dst, withIntermediateDirectories: true)
    print("sample\tpages\tsheets\tactive\tpengurus\tcheck\tmedian_ms\truns_ms\tread/parse/xlsx_ms(last run)\tfile")
    var total = 0.0, totalPages = 0
    for f in pdfs(in: src) {
        var times: [Double] = []
        var last: Converted? = nil
        for _ in 0..<runs {
            let c = try convert((src as NSString).appendingPathComponent(f), outDir: dst, day: day)
            times.append(c.ms); last = c
        }
        let s = times.sorted(), med = s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        total += med; totalPages += last!.pages
        let r = last!.result
        print("\(f)\t\(last!.pages)\t\(r.sheets)\t\(r.active)\t\(r.pengurus)\t\(r.check)\t\(String(format: "%.1f", med))\t\(times.map { String(format: "%.1f", $0) }.joined(separator: ","))\t\(last!.phases.map { String(format: "%.1f", $0) }.joined(separator: "/"))\t\(last!.file)")
    }
    print(String(format: "total of medians: %.1f ms over %d pages (%.2f ms/page)", total, totalPages, total / Double(max(1, totalPages))))

case "compare":
    guard args.count >= 4 else { usage() }
    let verbose = args.contains("-v")
    let names = ((try? FileManager.default.contentsOfDirectory(atPath: args[2])) ?? []).filter { $0.hasSuffix(".xlsx") && !$0.hasPrefix("~$") }.sorted()
    print("file\tsheets_python\tsheets_swift\tvalue_diffs\tstyle_diffs")
    for n in names {
        let b = (args[3] as NSString).appendingPathComponent(n)
        guard FileManager.default.fileExists(atPath: b) else { print("\(n)\tmissing in swift output"); continue }
        let d = try XlsxRead.compare((args[2] as NSString).appendingPathComponent(n), b)
        print("\(n)\t\(d.sheetsA.count)\t\(d.sheetsB.count)\t\(d.valueDiffs.count)\t\(d.styleDiffs.count)")
        if verbose { for x in d.valueDiffs { print("  value: \(x)") }; for x in d.styleDiffs.prefix(40) { print("  \(x)") } }
    }

default:
    usage()
}
