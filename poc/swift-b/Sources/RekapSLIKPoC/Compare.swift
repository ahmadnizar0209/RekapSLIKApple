import Foundation

/// Reads two .xlsx files and compares them sheet by sheet: cell values (strict) and the visible
/// styling (number format, font, fill, borders, alignment), merges, column widths and row heights.

final class XNode {
    let name: String
    var attrs: [String: String]
    var children: [XNode] = []
    var text = ""
    init(_ n: String, _ a: [String: String]) { name = n; attrs = a }
    func all(_ n: String) -> [XNode] { children.filter { $0.name == n } }
    func one(_ n: String) -> XNode? { children.first { $0.name == n } }
    func find(_ n: String) -> [XNode] { (name == n ? [self] : []) + children.flatMap { $0.find(n) } }
}

final class TreeBuilder: NSObject, XMLParserDelegate {
    var stack: [XNode] = [XNode("#root", [:])]
    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String] = [:]) {
        let local = e.split(separator: ":").last.map(String.init) ?? e
        let n = XNode(local, a); stack.last!.children.append(n); stack.append(n)
    }
    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) { stack.removeLast() }
    func parser(_ p: XMLParser, foundCharacters s: String) { stack.last!.text += s }
    static func parse(_ d: Data) -> XNode {
        let p = XMLParser(data: d); let b = TreeBuilder(); p.delegate = b; p.parse(); return b.stack[0]
    }
}

struct SheetDump {
    var values: [String: String] = [:]
    var styles: [String: String] = [:]
    var merges: Set<String> = []
    var widths: [String: String] = [:]
    var heights: [String: String] = [:]
    var gridlines = true
}

enum XlsxRead {
    static func load(_ path: String) throws -> [(String, SheetDump)] {
        let z = try ZipReader.entries(try Data(contentsOf: URL(fileURLWithPath: path)))
        let wb = TreeBuilder.parse(z["xl/workbook.xml"]!)
        let rels = TreeBuilder.parse(z["xl/_rels/workbook.xml.rels"]!).find("Relationship")
        var target: [String: String] = [:]
        for r in rels { target[r.attrs["Id"]!] = r.attrs["Target"]! }
        var shared: [String] = []
        if let ss = z["xl/sharedStrings.xml"] {
            shared = TreeBuilder.parse(ss).find("si").map { $0.find("t").map(\.text).joined() }
        }
        let st = TreeBuilder.parse(z["xl/styles.xml"]!)
        var numFmts: [String: String] = ["0": "General", "1": "0", "2": "0.00", "3": "#,##0", "4": "#,##0.00", "9": "0%", "10": "0.00%", "49": "@",
                                         "14": "mm-dd-yy"]
        for n in st.find("numFmt") { numFmts[n.attrs["numFmtId"]!] = n.attrs["formatCode"]! }
        func color(_ n: XNode?) -> String {
            guard let rgb = n?.attrs["rgb"] else { return "" }
            return String(rgb.suffix(6)).uppercased()
        }
        let fonts = st.one("styleSheet")!.one("fonts")!.all("font").map { f -> String in
            "\(f.one("name")?.attrs["val"] ?? "")/\(f.one("sz")?.attrs["val"].flatMap(Double.init).map { fmt($0) } ?? "")" +
            (f.one("b").map { $0.attrs["val"] != "0" } == true ? "/b" : "") + (f.one("i").map { $0.attrs["val"] != "0" } == true ? "/i" : "") +
            "/\(color(f.one("color")))"
        }
        let fills = st.one("styleSheet")!.one("fills")!.all("fill").map { f -> String in
            guard let p = f.one("patternFill"), p.attrs["patternType"] == "solid" else { return "" }
            return color(p.one("fgColor"))
        }
        let borders = st.one("styleSheet")!.one("borders")!.all("border").map { b -> String in
            ["left", "right", "top", "bottom"].map { s in
                guard let n = b.one(s), let style = n.attrs["style"] else { return "-" }
                return "\(style):\(color(n.one("color")))"
            }.joined(separator: ",")
        }
        let xfs = st.one("styleSheet")!.one("cellXfs")!.all("xf").map { x -> String in
            let a = x.one("alignment")
            let al = a.map { "\($0.attrs["horizontal"] ?? "")|\($0.attrs["vertical"] ?? "")|\($0.attrs["indent"] ?? "0")|\(["1", "true"].contains($0.attrs["wrapText"] ?? "") ? "wrap" : "")" } ?? "|||"
            return "fmt=\(numFmts[x.attrs["numFmtId"] ?? "0"] ?? "?") font=\(fonts[Int(x.attrs["fontId"] ?? "0")!]) fill=\(fills[Int(x.attrs["fillId"] ?? "0")!]) border=\(borders[Int(x.attrs["borderId"] ?? "0")!]) align=\(al)"
        }

        var out: [(String, SheetDump)] = []
        for s in wb.find("sheet") {
            let rid = s.attrs["r:id"] ?? s.attrs["id"] ?? ""
            var t = target[rid]!
            if t.hasPrefix("/") { t.removeFirst() } else { t = "xl/" + t }
            let ws = TreeBuilder.parse(z[t]!)
            var d = SheetDump()
            d.gridlines = ws.find("sheetView").first?.attrs["showGridLines"].map { !["0", "false"].contains($0) } ?? true
            for m in ws.find("mergeCell") { d.merges.insert(m.attrs["ref"]!) }
            for c in ws.find("col") {
                let lo = Int(c.attrs["min"]!)!, hi = Int(c.attrs["max"]!)!
                for k in lo...hi { d.widths[XSheet.col(k)] = c.attrs["width"].flatMap(Double.init).map { fmt($0) } }
            }
            for r in ws.find("row") { if let h = r.attrs["ht"] { d.heights[r.attrs["r"]!] = fmt(Double(h)!) } }
            for c in ws.find("c") {
                let ref = c.attrs["r"]!
                d.styles[ref] = xfs[Int(c.attrs["s"] ?? "0")!]
                if let f = c.one("f") { d.values[ref] = "=" + f.text; continue }
                switch c.attrs["t"] {
                case "s": if let v = c.one("v") { d.values[ref] = shared[Int(v.text)!] }
                case "inlineStr": d.values[ref] = c.find("t").map(\.text).joined()
                case "str": d.values[ref] = c.one("v")?.text ?? ""
                case "b": d.values[ref] = "bool:" + (c.one("v")?.text ?? "")
                default: if let v = c.one("v"), let n = Double(v.text) { d.values[ref] = "num:" + String(n) }
                }
            }
            out.append((s.attrs["name"]!, d))
        }
        return out
    }

    struct Diff { var sheetsA: [String]; var sheetsB: [String]; var valueDiffs: [String]; var styleDiffs: [String] }

    /// Compares b (Swift) against a (Python). Returns readable cell references only (no cell contents).
    static func compare(_ a: String, _ b: String) throws -> Diff {
        let A = try load(a), B = try load(b)
        var diff = Diff(sheetsA: A.map(\.0), sheetsB: B.map(\.0), valueDiffs: [], styleDiffs: [])
        for (name, sa) in A {
            guard let sb = B.first(where: { $0.0 == name })?.1 else { diff.valueDiffs.append("\(name): sheet missing"); continue }
            for ref in Set(sa.values.keys).union(sb.values.keys).sorted() where sa.values[ref] != sb.values[ref] {
                diff.valueDiffs.append("\(name)!\(ref)")
            }
            let blank = "fmt=General font=Calibri/11/ fill= border=-,-,-,- align=|||"
            for ref in Set(sa.styles.keys).union(sb.styles.keys).sorted() {
                let x = sa.styles[ref] ?? blank, y = sb.styles[ref] ?? blank
                if x != y { diff.styleDiffs.append("\(name)!\(ref) style: \(x)  <>  \(y)") }
            }
            if sa.merges != sb.merges { diff.styleDiffs.append("\(name) merges: only-python=\(sa.merges.subtracting(sb.merges).sorted()) only-swift=\(sb.merges.subtracting(sa.merges).sorted())") }
            for k in Set(sa.widths.keys).union(sb.widths.keys).sorted() where sa.widths[k] != sb.widths[k] {
                diff.styleDiffs.append("\(name) width \(k): \(sa.widths[k] ?? "-") <> \(sb.widths[k] ?? "-")")
            }
            for k in Set(sa.heights.keys).union(sb.heights.keys).sorted(by: { Int($0)! < Int($1)! }) where sa.heights[k] != sb.heights[k] {
                diff.styleDiffs.append("\(name) height row \(k): \(sa.heights[k] ?? "-") <> \(sb.heights[k] ?? "-")")
            }
            if sa.gridlines != sb.gridlines { diff.styleDiffs.append("\(name) gridlines differ") }
        }
        return diff
    }
}
