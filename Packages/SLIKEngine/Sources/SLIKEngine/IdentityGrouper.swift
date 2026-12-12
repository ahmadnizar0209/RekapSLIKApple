// Identity rule D3-3, facility-to-identity assignment by lender, and merge of two identities.
//
// D3-3 (Individu): a block is a separate identity when the normalised name (case, spaces and
// punctuation ignored), NIK, NPWP or date of birth differ. A blank or all-zero NPWP is "not
// reported" and never splits. The address never splits an identity; every distinct address is listed.
// Badan Usaha: one identity per NPWP.
import Foundation

public enum IdentityGrouper {
    /// One identity per distinct D3-3 key, in first-seen order. Never empty: an iDeb without identity
    /// blocks gets one empty identity (named from the debtor name block), as in the prototype.
    public static func group(_ blocks: [IdentityBlock], type: DebtorType) -> [Identity] {
        var groups: [Identity] = []
        for b in blocks {
            let idx = groups.firstIndex { g in
                if type == .badanUsaha { return (g.npwps.first ?? "") == b.npwp }
                return g.nik == b.nik && g.tanggal == b.tanggal
                    && ValueParsers.normalisedName(g.nama) == ValueParsers.normalisedName(b.nama)
                    && (g.npwps.isEmpty || b.npwp.isEmpty || g.npwps.contains(b.npwp))
            }
            let k: Int
            if let idx { k = idx } else {
                var g = Identity()
                g.nama = b.nama; g.nik = b.nik; g.tanggal = b.tanggal; g.akta = b.akta
                if type == .badanUsaha { g.npwps = [b.npwp] }
                groups.append(g); k = groups.count - 1
            }
            if !b.alamat.isEmpty && !groups[k].alamats.map(ValueParsers.normalisedAddress).contains(ValueParsers.normalisedAddress(b.alamat)) {
                groups[k].alamats.append(b.alamat)
            }
            if type == .individu, !b.npwp.isEmpty, !groups[k].npwps.contains(b.npwp) { groups[k].npwps.append(b.npwp) }
            if !b.pelapor.isEmpty { groups[k].pelapors.insert(ValueParsers.normalisedLender(b.pelapor)) }
        }
        return groups.isEmpty ? [Identity()] : groups
    }

    /// Identity of a facility, matched by the lender that reported it. The PDF can cut long lender
    /// names, so a prefix match counts. Returns nil when not exactly one identity matches.
    public static func owner(bank: String, identities: [Identity]) -> Int? {
        let b = ValueParsers.normalisedLender(bank)
        var hit = Set<Int>()
        for (k, g) in identities.enumerated() {
            for p in g.pelapors where p == b || p.hasPrefix(b) || b.hasPrefix(p) { hit.insert(k) }
        }
        return hit.count == 1 ? hit.first! : nil
    }

    /// Merges identity `b` into identity `a` ("Satu individu? Gabungkan"): addresses, NPWPs and lenders
    /// are combined, b's facilities move to a, later identities shift down. Totals are derived from the
    /// facilities, so they are recomputed automatically.
    public static func merge(_ doc: RekapDocument, _ a: Int, _ b: Int) -> RekapDocument {
        guard a != b, doc.identities.indices.contains(a), doc.identities.indices.contains(b) else { return doc }
        var d = doc
        var target = d.identities[a]
        let src = d.identities[b]
        for al in src.alamats where !target.alamats.map(ValueParsers.normalisedAddress).contains(ValueParsers.normalisedAddress(al)) {
            target.alamats.append(al)
        }
        for n in src.npwps where !n.isEmpty && !target.npwps.contains(n) { target.npwps.append(n) }
        target.pelapors.formUnion(src.pelapors)
        if (target.nama ?? "").isEmpty { target.nama = src.nama }
        d.identities[a] = target
        d.identities.remove(at: b)
        let newA = a > b ? a - 1 : a
        for i in d.facilities.indices {
            var f = d.facilities[i]
            if f.identityIndex == b { f.identityIndex = newA; f.flags.removeAll { $0 == .noIdentity } }
            else if f.identityIndex > b { f.identityIndex -= 1 }
            d.facilities[i] = f
        }
        return d
    }
}
