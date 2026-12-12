import Foundation

/// Thin wrapper over NSRegularExpression with Python `re` semantics where the port needs them.
/// All offsets are UTF-16 offsets into an NSString (the iDeb text is ASCII apart from rare letters).
struct Rx {
    let re: NSRegularExpression
    init(_ pattern: String, multiline: Bool = false) {
        // Python `re` semantics: only "\n" ends a line (ICU would also break on the "\f" page separator).
        re = try! NSRegularExpression(pattern: pattern, options: multiline ? [.anchorsMatchLines, .useUnixLineSeparators] : [.useUnixLineSeparators])
    }

    struct M {
        let r: NSTextCheckingResult
        let s: NSString
        /// Group text, or nil when the group did not take part (Python's None).
        func g(_ i: Int) -> String? {
            let rg = r.range(at: i)
            return rg.location == NSNotFound ? nil : s.substring(with: rg)
        }
        var start: Int { r.range.location }
        var end: Int { r.range.location + r.range.length }
    }

    func search(_ s: NSString, from: Int = 0) -> M? {
        guard from <= s.length else { return nil }
        // Python pattern.search(s, pos): "^" and look-behind still see the text before pos.
        return re.firstMatch(in: s as String, options: [.withTransparentBounds, .withoutAnchoringBounds],
                             range: NSRange(location: from, length: s.length - from)).map { M(r: $0, s: s) }
    }
    func search(_ s: String) -> M? { search(s as NSString) }

    func all(_ s: NSString) -> [M] {
        re.matches(in: s as String, range: NSRange(location: 0, length: s.length)).map { M(r: $0, s: s) }
    }

    func fullmatch(_ s: String) -> M? {
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, options: [.anchored], range: NSRange(location: 0, length: ns.length)),
              m.range.length == ns.length else { return nil }
        return M(r: m, s: ns)
    }

    static func escape(_ s: String) -> String { NSRegularExpression.escapedPattern(for: s) }
}

extension String {
    var strip: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Python slice s[a:b] on UTF-16 units, with negative indices and clamping.
    func py(_ a: Int?, _ b: Int?) -> String {
        let ns = self as NSString, n = ns.length
        func fix(_ i: Int) -> Int { i < 0 ? max(0, n + i) : min(i, n) }
        let lo = a.map(fix) ?? 0, hi = b.map(fix) ?? n
        return hi > lo ? ns.substring(with: NSRange(location: lo, length: hi - lo)) : ""
    }

    /// Python str.find (UTF-16 offset, -1 when absent).
    func find(_ sub: String) -> Int {
        let r = (self as NSString).range(of: sub)
        return r.location == NSNotFound ? -1 : r.location
    }

    /// Python str.split() with no argument.
    var pySplit: [String] { split(whereSeparator: { $0.isWhitespace }).map(String.init) }

    /// Python re.split(pattern, s).
    func reSplit(_ pattern: String) -> [String] {
        let ns = self as NSString
        var out: [String] = [], last = 0
        for m in (try! NSRegularExpression(pattern: pattern)).matches(in: self, range: NSRange(location: 0, length: ns.length)) {
            out.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
            last = m.range.location + m.range.length
        }
        out.append(ns.substring(from: last))
        return out
    }

    func sub(_ pattern: String, _ with: String) -> String {
        (try! NSRegularExpression(pattern: pattern)).stringByReplacingMatches(
            in: self, range: NSRange(location: 0, length: (self as NSString).length), withTemplate: with)
    }
}
