// rekapslik-poc: iDeb PDF(s) → RekapSLIK_<Nama>_<yyyy-mm-dd>.xlsx
//
//   rekapslik-poc [--out DIR] [--date yyyy-mm-dd] [--runs N] <file.pdf | folder>...
//   rekapslik-poc --text <file.pdf>          layout text (debugging only; contains debtor data)
//
// Prints one line per PDF: file name, active facilities, check result, identities, pengurus and
// timings (median of --runs runs of PDF read + parse + xlsx export). No debtor data is printed.
import Foundation

var args = Array(CommandLine.arguments.dropFirst())
func opt(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let v = args[i + 1]; args.removeSubrange(i...(i + 1)); return v
}

if args.first == "--text", args.count >= 2 {
    print(LayoutText.render(try PDFiumText.read(args[1])), terminator: "")
    exit(0)
}
let outDir = URL(fileURLWithPath: opt("--out") ?? "swift-output", isDirectory: true)
let day: String = opt("--date") ?? {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); return f.string(from: Date())
}()
let runs = Int(opt("--runs") ?? "1") ?? 1
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

var pdfs: [URL] = []
for a in args {
    var isDir: ObjCBool = false
    let u = URL(fileURLWithPath: a)
    if FileManager.default.fileExists(atPath: a, isDirectory: &isDir), isDir.boolValue {
        let items = try FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)
        pdfs += items.filter { $0.pathExtension.lowercased() == "pdf" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    } else { pdfs.append(u) }
}
let rxSafe = Rx("[^A-Za-z0-9]+")

func process(_ pdf: URL) throws -> (URL, (Int, Int?, Int, Int), Debtor, [Double]) {
    let t0 = DispatchTime.now().uptimeNanoseconds
    let pages = try PDFiumText.read(pdf.path)
    let t1 = DispatchTime.now().uptimeNanoseconds
    let text = LayoutText.render(pages)
    let d = Fill.parse(text)
    let t2 = DispatchTime.now().uptimeNanoseconds
    let stem = pdf.deletingPathExtension().lastPathComponent
    let safe = rxSafe.sub(d.nama.isEmpty ? stem : d.nama, "_").trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    let url = outDir.appendingPathComponent("RekapSLIK_\(safe)_\(day).xlsx")
    let r = try Builder.write(d, to: url)
    let t3 = DispatchTime.now().uptimeNanoseconds
    return (url, r, d, [Double(t1 - t0), Double(t2 - t1), Double(t3 - t2), Double(t3 - t0)].map { $0 / 1e6 })
}

func median(_ xs: [Double]) -> Double { let s = xs.sorted(); return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2 }

print("file\tpages\tactive\tcheck\tidentities\tpengurus\tread_ms\tparse_ms\texport_ms\ttotal_ms\toutput")
for pdf in pdfs {
    var times: [[Double]] = []
    var last: (URL, (Int, Int?, Int, Int), Debtor, [Double])!
    for _ in 0..<max(1, runs) { last = try process(pdf); times.append(last.3) }
    let (url, r, d, _) = last
    let grand = d.active.reduce(0) { $0 + ($1.out ?? 0) }
    let chk = d.ringkasan == nil ? "-" : (grand == d.ringkasan! ? "Cocok" : "Selisih")
    let med = (0..<4).map { i in median(times.map { $0[i] }) }
    let pageCount = (try? PDFiumText.read(pdf.path).count) ?? 0
    print([pdf.lastPathComponent, String(pageCount), String(r.0), chk, String(r.2), String(r.3)].joined(separator: "\t") + "\t"
          + med.map { String(format: "%.1f", $0) }.joined(separator: "\t") + "\t" + url.lastPathComponent)
}
