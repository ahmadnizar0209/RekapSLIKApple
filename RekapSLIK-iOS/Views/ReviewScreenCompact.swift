// iPhone review (Screen 3, option B): emerald header with the name, "{n} kreditur · Rp {total} · Kol
// terburuk {k}" and the Cocok chip; tabs Fasilitas / Debitur / Identitas 2 "!" (with "Satu individu?
// Gabungkan" inside that tab); facility cards (No. Bank, Jenis · hal. N, Plafond, Outstanding, Kol
// terburuk / terkini, flag or "Diedit" badge); gold "Ekspor ke Excel". Tapping a card opens the edit form.
import SwiftUI
import SLIKEngine

struct ReviewScreenCompact: View {
    @Environment(AppEnvironment.self) private var env
    @State private var tab: Tab = .facilities
    @State private var editing = false

    enum Tab: Hashable { case facilities, debtor, identity(Int) }

    var body: some View {
        let vm = env.review!
        VStack(spacing: 0) {
            header(vm)
            tabs(vm)
            if let mp = vm.multiPart {
                MultiPartNotice(part: mp.part, total: mp.total)
                    .padding(.horizontal, 16).padding(.top, 10)
            }
            ScrollView {
                LazyVStack(spacing: 10) {
                    switch tab {
                    case .facilities:
                        cards(vm)
                    case .debtor:
                        IdentityDetails(identity: vm.document?.identities.first, business: vm.document?.debtorType == .badanUsaha)
                    case .identity:
                        if vm.document?.debtorType == .individu {
                            Button { env.review.merge(); tab = .facilities } label: {
                                Label(Messages.t("M-305"), systemImage: "arrow.left.arrow.right").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(ChipButtonStyle())
                        }
                        IdentityDetails(identity: vm.document?.identities[safe: vm.selectedIdentity], business: vm.document?.debtorType == .badanUsaha)
                        cards(vm)
                    }
                }
                .padding(16)
            }
            HStack(spacing: 10) {
                // Two equal halves of the same height: each label stretches to fill the
                // row (whose height the HStack's fixedSize below caps at the taller button).
                Button { env.review.goHome() } label: {
                    Label(Messages.t("X-081"), systemImage: "house")
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
                Button { env.export.request() } label: {
                    Label(env.export.exportButtonTitle, systemImage: "tablecells")
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(GoldButtonStyle())
                .disabled(env.export.isExporting)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        .background(Theme.background)
        .sheet(isPresented: $editing, onDismiss: { env.review.closePage() }) {
            // Passed on explicitly: when the iPad app runs on a Mac, the sheet does not inherit AppEnvironment.
            FacilityEditSheet()
                .environment(env)
                .environment(\.locale, AppLanguage.shared.locale)
        }
        .onChange(of: vm.identityCount) { _, n in
            if case .identity(let i) = tab, i >= n { tab = .facilities }
        }
    }

    func header(_ vm: ReviewViewModel) -> some View {
        let s = vm.document?.summary(of: 0)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { env.review.goHome() } label: { HStack(spacing: 8) { BrandMark(); Text(verbatim: AppConfig.appName).font(.headline).foregroundStyle(Theme.onBrand) } }
                    .buttonStyle(.plain).accessibilityLabel(Messages.t("X-081"))
                Spacer()
                if vm.openFlagCount > 0 {
                    Button { env.review.moveToFlag(forward: true); editing = true } label: {
                        Label("\(vm.openFlagCount)", systemImage: "flag").font(.caption.weight(.bold))
                            .foregroundStyle(Theme.flag).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Theme.flagBackground))
                    }
                    .accessibilityLabel(Messages.f("M-309", vm.openFlagCount))
                }
            }
            Text(vm.document?.name(of: 0) ?? "").font(.title.weight(.bold)).foregroundStyle(Theme.onBrand).lineLimit(2)
            Text(Messages.f("X-102", s?.jumlahKreditur ?? 0, Messages.shortRupiah(s?.totalOutstanding ?? 0), s?.kolTerburuk.map(String.init) ?? "-"))
                .font(.footnote).foregroundStyle(Theme.onBrandSecondary)
            if let c = vm.check, c.status != .notAvailable {
                Label(c.status == .cocok ? Messages.t("X-065") : Messages.t("X-064"), systemImage: c.status == .cocok ? "checkmark" : "exclamationmark.triangle")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.onBrand)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(.white.opacity(0.18)))
                    .accessibilityLabel(c.status == .cocok ? Messages.t("M-307") : Messages.f("M-308", Messages.amount(c.difference)))
            }
            if vm.justMerged {
                Button(Messages.pair("M-306", 1)) { env.review.undoMerge() }
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.onBrandGold)
            }
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brandGradient.ignoresSafeArea(edges: .top))
    }

    func tabs(_ vm: ReviewViewModel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                tabButton(Messages.t("X-100"), .facilities) { env.review.selectIdentity(0) }
                tabButton(Messages.t("X-101"), .debtor) { env.review.selectIdentity(0) }
                if vm.identityCount > 1 { identityMenu(vm) }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

    /// The other identities (2, 3, ...) in one dropdown, so any number of them fits the tab row.
    func identityMenu(_ vm: ReviewViewModel) -> some View {
        var current: Int? = nil
        if case .identity(let i) = tab { current = i }
        let selected = current != nil
        let title = current.map { Messages.f("M-304", $0 + 1) + " !" } ?? Messages.f("X-165", vm.identityCount - 1)
        return Menu {
            ForEach(1..<vm.identityCount, id: \.self) { i in
                Button { tab = .identity(i); env.review.selectIdentity(i) } label: {
                    if current == i {
                        Label(Messages.f("M-304", i + 1) + " !", systemImage: "checkmark")
                    } else {
                        Text(Messages.f("M-304", i + 1) + " !")
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(title).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2.weight(.bold))
            }
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Theme.onBrand : Theme.label)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(selected ? Theme.primary : Theme.surface))
            .overlay(Capsule().stroke(Theme.line, lineWidth: selected ? 0 : 1))
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    func tabButton(_ title: String, _ t: Tab, action: @escaping () -> Void) -> some View {
        Button { tab = t; action() } label: {
            Text(title).font(.subheadline.weight(tab == t ? .semibold : .regular))
                .foregroundStyle(tab == t ? Theme.onBrand : Theme.label)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(Capsule().fill(tab == t ? Theme.primary : Theme.surface))
                .overlay(Capsule().stroke(Theme.line, lineWidth: tab == t ? 0 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(tab == t ? [.isSelected] : [])
    }

    @ViewBuilder
    func cards(_ vm: ReviewViewModel) -> some View {
        let facs = vm.facilities
        if facs.isEmpty {
            Text(Messages.t("M-319")).font(.callout).foregroundStyle(Theme.secondaryLabel).frame(maxWidth: .infinity).padding(20)
        }
        ForEach(Array(facs.enumerated()), id: \.element.id) { i, f in
            Button { env.review.select(f); editing = true } label: { FacilityCard(facility: f, number: i + 1) }
                .buttonStyle(.plain)
        }
    }
}

/// One facility card.
struct FacilityCard: View {
    var facility: Facility
    var number: Int

    var body: some View {
        let f = facility
        let flagged = f.isOpenFlag
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(number) + ". " + f.namaBank).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.label).lineLimit(2)
                Spacer(minLength: 8)
                pageLabel.lineLimit(1)
            }
            HStack(alignment: .top, spacing: 14) {
                value(Messages.t("X-033"), Messages.amount(f.plafond), edited: f.edited.contains(.plafond))
                value(Messages.t("X-034"), Messages.amount(f.outstanding), edited: f.edited.contains(.outstanding))
                value(Messages.t("X-104"), kolText, edited: false)
            }
            if flagged {
                Label(f.flags.contains(.akadEmpty) ? Messages.t("X-106") : Messages.t("M-310"), systemImage: "flag")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.flag)
            } else if !f.edited.isEmpty {
                Text(Messages.t("X-105")).font(.caption.weight(.semibold)).foregroundStyle(Theme.editedBorder)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(flagged ? Theme.flagBackground : Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius)
            .stroke(borderColor))
        .accessibilityElement(children: .combine)
    }

    var kindText: String {
        let jenis: String = facility.jenisFasilitas.replacingOccurrences(of: "Kredit/Pembiayaan - ", with: "")
        return jenis + " · " + Messages.t("X-103") + " "
    }

    var pageLabel: Text {
        let kind: Text = Text(kindText).font(.caption).foregroundStyle(Theme.secondaryLabel)
        let page: Text = Text(String(facility.page)).font(.caption.weight(.semibold)).foregroundStyle(Theme.accent).underline()
        return kind + page
    }

    var kolText: String {
        let a: String = facility.kolTerburuk.map { String($0) } ?? "-"
        let b: String = facility.kolTerkini.map { String($0) } ?? "-"
        return a + " / " + b
    }

    var borderColor: Color {
        if facility.isOpenFlag { return Theme.flag.opacity(0.5) }
        return facility.edited.isEmpty ? Theme.line : Theme.editedBorder
    }

    func value(_ label: String, _ v: String, edited: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(Theme.secondaryLabel)
            Text(v).font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.label)
                .padding(.horizontal, edited ? 3 : 0)
                .background(RoundedRectangle(cornerRadius: 3).fill(edited ? Theme.edited : .clear))
        }
    }
}

/// "Debitur" tab and the extra-identity tabs: the identity fields as read from the iDeb.
struct IdentityDetails: View {
    var identity: Identity?
    var business: Bool

    var body: some View {
        if let id = identity {
            VStack(alignment: .leading, spacing: 10) {
                if let n = id.nama, !n.isEmpty { row("X-113", n) }
                if !business, !id.nik.isEmpty { row("X-114", id.nik) }
                if !id.npwps.isEmpty { row("X-115", id.npwps.joined(separator: " / ")) }
                if !id.tanggal.isEmpty { row("X-116", id.tanggal) }
                if business, !id.akta.isEmpty { row("X-118", id.akta) }
                if !id.alamats.isEmpty {
                    row("X-117", id.alamats.count == 1 ? id.alamats[0]
                        : id.alamats.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14)
        }
    }

    func row(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Messages.t(key)).font(.caption).foregroundStyle(Theme.secondaryLabel)
            Text(value).font(.callout).foregroundStyle(Theme.label).textSelection(.enabled)
        }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
