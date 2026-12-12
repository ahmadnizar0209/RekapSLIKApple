// Indonesian values and the compiled pattern library (PoC Regex.swift + the value helpers of Parser.swift).
// - dates: "27 Juni 2015" (iDeb) and "27-06-2015" (typed by the user)
// - amounts: "40.000.000,00" (dots group thousands, comma decimals, "Rp" ignored), full precision
// - percentages: "9,06 %" or "9.06" -> 0.0906
// Unreadable values return nil (shown blank and flagged), never 0.
//
// Regex notes kept from the PoC: `.useUnixLineSeparators` so only "\n" ends a line (ICU would also
// break at the page separator "\f"); searches from an offset use non-anchoring, transparent bounds,
// like Python's pattern.search(text, pos); all offsets are UTF-16 offsets into an NSString.
import Foundation

struct RxMatch {
    let r: NSTextCheckingResult
    let s: NSString
    var start: Int { r.range.location }
    var end: Int { NSMaxRange(r.range) }
    func g(_ i: Int) -> String? {
        let rg = r.range(at: i)
        return rg.location == NSNotFound ? nil : s.substring(with: rg)
    }
    func gs(_ i: Int) -> String { g(i) ?? "" }
    var whole: String { s.substring(with: r.range) }
}

/// NSRegularExpression is immutable and thread-safe once built.
final class Rx: @unchecked Sendable {
    let re: NSRegularExpression
    init(_ pattern: String, multiline: Bool = false) {
        var o: NSRegularExpression.Options = [.useUnixLineSeparators]
        if multiline { o.insert(.anchorsMatchLines) }
        re = try! NSRegularExpression(pattern: pattern, options: o)
    }
    func search(_ s: NSString, from: Int = 0) -> RxMatch? {
        guard from <= s.length else { return nil }
        let range = NSRange(location: from, length: s.length - from)
        return re.firstMatch(in: s as String, options: [.withoutAnchoringBounds, .withTransparentBounds], range: range).map { RxMatch(r: $0, s: s) }
    }
    func search(_ s: String) -> RxMatch? { search(s as NSString) }
    func finditer(_ s: NSString) -> [RxMatch] {
        re.matches(in: s as String, range: NSRange(location: 0, length: s.length)).map { RxMatch(r: $0, s: s) }
    }
    func fullmatch(_ s: String) -> RxMatch? {
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, options: [.anchored], range: NSRange(location: 0, length: ns.length)),
              m.range.length == ns.length else { return nil }
        return RxMatch(r: m, s: ns)
    }
    func sub(_ s: String, _ template: String) -> String {
        re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: template)
    }
    func split(_ s: String) -> [String] {
        let ns = s as NSString
        var out: [String] = [], last = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
            last = NSMaxRange(m.range)
        }
        out.append(ns.substring(from: last))
        return out
    }
}

extension String {
    var py_strip: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    /// Python str.find (UTF-16 offset, -1 when absent)
    func py_find(_ sub: String) -> Int {
        let r = (self as NSString).range(of: sub)
        return r.location == NSNotFound ? -1 : r.location
    }
    /// Python slicing s[a:b] (negative and out-of-range bounds as Python treats them)
    func py_slice(_ a: Int?, _ b: Int?) -> String {
        let ns = self as NSString, n = ns.length
        func norm(_ x: Int?, _ dflt: Int) -> Int {
            guard var x else { return dflt }
            if x < 0 { x += n }
            return min(max(x, 0), n)
        }
        let lo = norm(a, 0), hi = norm(b, n)
        return hi > lo ? ns.substring(with: NSRange(location: lo, length: hi - lo)) : ""
    }
}

public enum ValueParsers {
    static let months = ["Januari": 1, "Februari": 2, "Maret": 3, "April": 4, "Mei": 5, "Juni": 6, "Juli": 7,
                         "Agustus": 8, "September": 9, "Oktober": 10, "November": 11, "Desember": 12]
    static let monthNames = ["Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus",
                             "September", "Oktober", "November", "Desember"]
    static let DATE = #"(\d{2}) ([A-Z][a-z]+) (\d{4})"#
    static let rxDate = Rx(DATE)
    static let rxNumericDate = Rx(#"(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})"#)

    /// Gregorian calendar in UTC: dates are calendar days, never shifted by the time zone.
    public static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()

    /// "27 Juni 2015" -> date (iDeb form only; the PoC's todate).
    public static func iDebDate(_ d: String?) -> Date? {
        guard let m = rxDate.fullmatch(d ?? ""), let mon = months[m.gs(2)] else { return nil }
        return validDate(Int(m.gs(3)), mon, Int(m.gs(1)))
    }

    /// "27 Juni 2015" or "27-06-2015" (also "/" and ".") -> date. Used for values typed by the user.
    public static func date(_ s: String) -> Date? {
        let t = s.py_strip
        if let d = iDebDate(t) { return d }
        guard let m = rxNumericDate.fullmatch(t) else { return nil }
        return validDate(Int(m.gs(3)), Int(m.gs(2)), Int(m.gs(1)))
    }

    static func validDate(_ y: Int?, _ m: Int?, _ d: Int?) -> Date? {
        guard let y, let m, let d, (1...12).contains(m), (1...31).contains(d) else { return nil }
        let c = DateComponents(year: y, month: m, day: d)
        guard let date = utc.date(from: c), utc.component(.day, from: date) == d else { return nil }
        return date
    }

    /// Date as the iDeb prints it ("27 Juni 2015").
    public static func iDebString(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%02d %@ %04d", c.day!, monthNames[c.month! - 1], c.year!)
    }

    /// Date as typed in the review form ("27-06-2015").
    public static func formString(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%02d-%02d-%04d", c.day!, c.month!, c.year!)
    }

    /// "Rp 40.000.000,00" -> 40000000.00. nil when empty or unreadable (never 0).
    public static func amount(_ s: String) -> Rupiah? {
        var t = s.replacingOccurrences(of: "Rp", with: "").py_strip
        if t.isEmpty { return nil }
        var negative = false
        if t.hasPrefix("-") { negative = true; t = String(t.dropFirst()).py_strip }
        let parts = t.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let intPart = parts[0].replacingOccurrences(of: ".", with: "")
        guard !intPart.isEmpty, intPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        var text = intPart
        if parts.count == 2 {
            let frac = String(parts[1])
            guard frac.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            if !frac.isEmpty { text += "." + frac }
        }
        guard let v = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        return negative ? -v : v
    }

    /// "9,06 %" or "9.06" -> 0.0906. nil when empty or unreadable.
    public static func percent(_ s: String) -> Double? {
        let t = s.replacingOccurrences(of: "%", with: "").py_strip
        if t.isEmpty { return nil }
        guard let v = Double(t.replacingOccurrences(of: ",", with: ".")) else { return nil }
        return v / 100
    }

    /// Whole number, nil when unreadable.
    public static func integer(_ s: String) -> Int? { Int(s.py_strip) }

    // MARK: labelled fields in a block ("Label  value")

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var fieldCache: [String: Rx] = [:]

    /// Value printed after `label` (two or more spaces between), "" when absent.
    /// `date: true` keeps only an iDeb date ("27 Juni 2015"), else "".
    static func field(_ block: NSString, _ label: String, date: Bool = false) -> String {
        cacheLock.lock()
        let rx: Rx
        if let c = fieldCache[label] { rx = c } else {
            rx = Rx(#"(?<!\S)"# + NSRegularExpression.escapedPattern(for: label) + #"[ \t]{2,}(\S(?:.*?\S)?)(?=[ \t]{2,}|$)"#, multiline: true)
            fieldCache[label] = rx
        }
        cacheLock.unlock()
        var v = rx.search(block)?.gs(1).py_strip ?? ""
        if date && rxDate.fullmatch(v) == nil { v = "" }
        return v
    }

    // MARK: normalisation used by rule D3-3

    static let rxNonAlnum = Rx("[^A-Z0-9]")
    static let rxTok = Rx(#"[A-Z]+|\d+"#)
    static let rxSpaces = Rx(#"\s+"#)

    /// Name with case, spaces and punctuation ignored.
    public static func normalisedName(_ x: String?) -> String { rxNonAlnum.sub((x ?? "").uppercased(), "") }

    /// Address as a sorted bag of words/numbers (leading zeros dropped), so the same address written
    /// differently is listed once.
    public static func normalisedAddress(_ x: String?) -> String {
        let up = (x ?? "").uppercased() as NSString
        let toks = rxTok.finditer(up).map { m -> String in
            let s = m.whole
            return s.allSatisfy(\.isNumber) ? String(Int(s) ?? 0) : s
        }
        return toks.sorted { Array($0.unicodeScalars.map(\.value)).lexicographicallyPrecedes($1.unicodeScalars.map(\.value)) }.joined(separator: " ")
    }

    /// Lender name: whitespace collapsed, lower case.
    public static func normalisedLender(_ x: String?) -> String { rxSpaces.sub(x ?? "", " ").py_strip.lowercased() }

    /// NPWP: blank or all zeros = not reported.
    public static func reportedNPWP(_ s: String) -> String { Set(s).isSubset(of: ["0"]) ? "" : s }
}
