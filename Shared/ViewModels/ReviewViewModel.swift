// Review screen: identity sheets, summary tiles, facility selection, next/previous flag, edit drafts
// and save, "Tandai sudah dicek", merge and undo merge, the page viewer, the Cocok/Selisih chip and the
// discard choices.
import Foundation
import Observation
import SLIKEngine

/// Editable text of one facility in the side panel.
struct FacilityDraft: Equatable {
    var akad = "", plafond = "", outstanding = "", pricing = "", tenor = "", kolTerburuk = "", kolTerkini = "", restrukturKe = "", jaminan = ""

    init() {}
    init(_ f: Facility) {
        akad = Messages.date(f.tanggalAkadTermuda)
        plafond = Messages.amount(f.plafond)
        outstanding = Messages.amount(f.outstanding)
        pricing = f.pricing.map { Messages.percent($0).replacingOccurrences(of: "%", with: "") } ?? ""
        tenor = f.tenor.map(String.init) ?? ""
        kolTerburuk = f.kolTerburuk.map(String.init) ?? ""
        kolTerkini = f.kolTerkini.map(String.init) ?? ""
        restrukturKe = f.restrukturKe.map(String.init) ?? ""
        jaminan = f.jaminan ?? ""
    }
}

/// Page viewer state (the iDeb page in the side panel).
struct PageViewerState: Equatable {
    var page: Int
    var image: PageImage?
    var zoom: Double = 1
    var failed = false
}

@MainActor
@Observable
final class ReviewViewModel {
    @ObservationIgnored unowned let env: AppEnvironment

    var selectedIdentity = 0
    private(set) var selectedFacilityID: Int?
    var draft = FacilityDraft()
    /// Fields of the draft that could not be read (shown with a message under the field).
    private(set) var invalidFields: Set<FacilityColumn> = []
    private(set) var pageViewer: PageViewerState?
    /// The last change was a merge (shows "Batalkan gabung").
    private(set) var justMerged = false

    init(env: AppEnvironment) { self.env = env }

    func reset() {
        selectedIdentity = 0
        selectedFacilityID = nil
        draft = FacilityDraft()
        invalidFields = []
        pageViewer = nil
        justMerged = false
    }

    // MARK: derived

    var document: RekapDocument? { env.session.document }
    var identityCount: Int { document?.identities.count ?? 0 }
    var facilities: [Facility] { document?.facilities(of: selectedIdentity) ?? [] }
    var summary: IdentitySummary? { document?.summary(of: selectedIdentity) }
    var check: CheckResult? { document?.check }
    /// Part X of Y when the iDeb footer says "bagian ke X dari Y" with Y > 1 (notice only; files are not merged).
    var multiPart: (part: Int, total: Int)? {
        guard let src = document?.source, src.isMultiPart, let y = src.partCount else { return nil }
        return (src.part ?? 1, y)
    }
    var openFlagCount: Int { document?.openFlagCount ?? 0 }
    var title: String { document?.name(of: selectedIdentity) ?? "" }
    var selectedFacility: Facility? { document?.facilities.first { $0.id == selectedFacilityID } }
    var exportsLeft: Int { env.quota.remaining }

    /// Row number in the current sheet (1-based) of a facility.
    func rowNumber(of f: Facility) -> Int { (facilities.firstIndex { $0.id == f.id } ?? 0) + 1 }

    /// Flag reason text for the side panel.
    func flagMessage(_ f: Facility) -> String? {
        guard let r = f.flags.first else { return nil }
        let id = CheckEngine.messageID(for: r)
        return id == "M-313" ? Messages.t(id) : Messages.f(id, f.page)
    }

    // MARK: selection and flags

    func select(_ f: Facility) {
        selectedFacilityID = f.id
        if f.identityIndex != selectedIdentity { selectedIdentity = f.identityIndex }
        draft = FacilityDraft(f)
        invalidFields = []
        pageViewer = nil
    }

    func selectIdentity(_ i: Int) {
        guard i != selectedIdentity else { return }
        selectedIdentity = i
        selectedFacilityID = nil
        pageViewer = nil
    }

    /// Next (or previous) row that still needs checking, across all sheets, wrapping around.
    func moveToFlag(forward: Bool) {
        guard let doc = document else { return }
        let flagged = doc.facilities.filter(\.isOpenFlag)
        guard !flagged.isEmpty else { return }
        let ids = flagged.map(\.id)
        let target: Int
        if let cur = selectedFacilityID, let i = doc.facilities.firstIndex(where: { $0.id == cur }) {
            let after = doc.facilities[(forward ? i + 1 : 0)..<(forward ? doc.facilities.count : i)].filter(\.isOpenFlag)
            if forward { target = after.first?.id ?? ids.first! } else { target = after.last?.id ?? ids.last! }
        } else {
            target = forward ? ids.first! : ids.last!
        }
        if let f = doc.facilities.first(where: { $0.id == target }) { select(f) }
    }

    // MARK: editing

    /// "Simpan": parses the draft and applies the changed values; unreadable input is refused per field.
    func saveDraft() {
        guard let f = selectedFacility else { return }
        var bad: Set<FacilityColumn> = []
        func amount(_ s: String, _ c: FacilityColumn) -> Rupiah?? {
            let t = s.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { return .some(nil) }
            guard let v = ValueParsers.amount(t) else { bad.insert(c); return nil }
            return .some(v)
        }
        func int(_ s: String, _ c: FacilityColumn, _ range: ClosedRange<Int>? = nil) -> Int?? {
            let t = s.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { return .some(nil) }
            guard let v = Int(t), range.map({ $0.contains(v) }) ?? true else { bad.insert(c); return nil }
            return .some(v)
        }
        var akad: Date?? = .some(nil)
        let akadText = draft.akad.trimmingCharacters(in: .whitespaces)
        if !akadText.isEmpty { if let d = ValueParsers.date(akadText) { akad = .some(d) } else { bad.insert(.tanggalAkadTermuda); akad = nil } }
        var pricing: Double?? = .some(nil)
        let pr = draft.pricing.trimmingCharacters(in: .whitespaces)
        if !pr.isEmpty { if let v = ValueParsers.percent(pr) { pricing = .some(v) } else { bad.insert(.pricing); pricing = nil } }
        let plafond = amount(draft.plafond, .plafond), outstanding = amount(draft.outstanding, .outstanding)
        let tenor = int(draft.tenor, .tenor), kolW = int(draft.kolTerburuk, .kolTerburuk, 1...5)
        let kolN = int(draft.kolTerkini, .kolTerkini, 1...5), rke = int(draft.restrukturKe, .restrukturKe, 0...999)
        invalidFields = bad
        guard bad.isEmpty, let akad, let pricing, let plafond, let outstanding, let tenor, let kolW, let kolN, let rke else { return }
        let jaminan = draft.jaminan.trimmingCharacters(in: .whitespaces)
        env.session.update { doc in
            guard let i = doc.facilities.firstIndex(where: { $0.id == f.id }) else { return }
            var x = doc.facilities[i]
            func set<T: Equatable>(_ kp: WritableKeyPath<Facility, T>, _ v: T, _ c: FacilityColumn) {
                if x[keyPath: kp] != v { x[keyPath: kp] = v; x.edited.insert(c) }
            }
            set(\.tanggalAkadTermuda, akad, .tanggalAkadTermuda)
            set(\.plafond, plafond, .plafond)
            set(\.outstanding, outstanding, .outstanding)
            set(\.pricing, pricing, .pricing)
            set(\.tenor, tenor, .tenor)
            set(\.kolTerburuk, kolW, .kolTerburuk)
            set(\.kolTerkini, kolN, .kolTerkini)
            set(\.restrukturKe, rke, .restrukturKe)
            if let r = rke { set(\.flagRestrukturisasi, r > 0 ? "Ya" : "Tidak", .flagRestrukturisasi) }
            set(\.jaminan, jaminan.isEmpty ? nil : jaminan, .jaminan)
            doc.facilities[i] = x
        }
        justMerged = false
        if let g = selectedFacility { draft = FacilityDraft(g) }
    }

    /// "Tandai sudah dicek": the row leaves the flag count; the reason stays visible.
    func markChecked() {
        guard let f = selectedFacility, !f.flags.isEmpty else { return }
        env.session.update { doc in
            if let i = doc.facilities.firstIndex(where: { $0.id == f.id }) { doc.facilities[i].checked = true }
        }
        justMerged = false
    }

    // MARK: merge

    /// "Satu individu? Gabungkan": merges the shown identity into the first one (or identity 2 into 1).
    func merge() {
        guard identityCount > 1 else { return }
        let b = selectedIdentity == 0 ? 1 : selectedIdentity
        env.session.update { $0 = SLIKEngine.merge($0, 0, b) }
        selectedIdentity = 0
        selectedFacilityID = nil
        pageViewer = nil
        justMerged = true
        PrivacyLog.event("review.merge")
    }

    /// "Batalkan gabung" (possible until export).
    func undoMerge() {
        guard justMerged else { return }
        env.session.undo()
        justMerged = false
        selectedFacilityID = nil
    }

    // MARK: page viewer

    func openPage(_ page: Int) {
        guard let doc = document, (1...max(1, doc.source.pageCount)).contains(page) else { return }
        pageViewer = PageViewerState(page: page, image: nil, zoom: pageViewer?.zoom ?? 1)
        guard let engine = env.session.engine else { pageViewer?.failed = true; return }
        Task { [weak self] in
            do {
                let img = try await engine.renderPage(page, scale: 2)
                guard let self, self.pageViewer?.page == page else { return }
                self.pageViewer?.image = img
            } catch {
                guard let self, self.pageViewer?.page == page else { return }
                self.pageViewer?.failed = true
            }
        }
    }

    func stepPage(_ delta: Int) { if let p = pageViewer?.page { openPage(p + delta) } }
    func zoom(_ delta: Double) { if pageViewer != nil { pageViewer!.zoom = min(3, max(0.5, pageViewer!.zoom + delta)) } }
    func closePage() { pageViewer = nil }

    // MARK: leaving

    /// RS mark = home.
    func goHome() { env.leaveDocument(.home) }
}
