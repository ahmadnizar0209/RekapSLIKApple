// Small helpers so fill.py's Python `re` calls port one to one.
// - `.useUnixLineSeparators`: only "\n" ends a line, as in Python (ICU would also break at "\f").
// - searches from an offset use non-anchoring, transparent bounds, like Python's pattern.search(t, pos).
// - all offsets are UTF-16 offsets into an NSString.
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

final class Rx {
    let re: NSRegularExpression
    init(_ pattern: String, multiline: Bool = false) {
        var o: NSRegularExpression.Options = [.useUnixLineSeparators]
        if multiline { o.insert(.anchorsMatchLines) }
        re = try! NSRegularExpression(pattern: pattern, options: o)
    }
    func search(_ s: NSString, from: Int = 0) -> RxMatch? {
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
    /// Python str.find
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
