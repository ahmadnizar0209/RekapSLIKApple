// Screen 3, option C (wide): top bar (RS = home, name, identity tabs, merge, check chip, gold Export),
// summary tiles, the facility table with flag arrows, legend and totals, and the side panel.
import SwiftUI
import SLIKEngine

struct ReviewScreenWide: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.review!
        VStack(spacing: 14) {
            topBar(vm)
            tiles(vm)
            HStack(alignment: .top, spacing: 14) {
                tableCard(vm)
                FacilityDetailPanel()
                    .frame(width: 340)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
    }

    // MARK: top bar

    func topBar(_ vm: ReviewViewModel) -> some View {
        HStack(spacing: 12) {
            Button { env.review.goHome() } label: { BrandMark() }
                .buttonStyle(.plain).help(Messages.t("X-081")).accessibilityLabel(Messages.t("X-081"))
            Text(vm.title).font(Theme.screenTitle).foregroundStyle(Theme.label).lineLimit(1)
            if vm.identityCount > 1 {
                HStack(spacing: 0) {
                    ForEach(0..<vm.identityCount, id: \.self) { i in
                        Button { env.review.selectIdentity(i) } label: {
                            HStack(spacing: 4) {
                                Text(Messages.f("M-304", i + 1))
                                if i > 0 { Text(verbatim: "!").fontWeight(.heavy).foregroundStyle(Theme.flag) }
                            }
                            .font(.callout.weight(vm.selectedIdentity == i ? .semibold : .regular))
                            .foregroundStyle(vm.selectedIdentity == i ? Theme.primary : Theme.secondaryLabel)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(vm.selectedIdentity == i ? Theme.surface : .clear))
                        }.buttonStyle(.plain)
                    }
                }
                .padding(3).background(RoundedRectangle(cornerRadius: 9).fill(Theme.accentSoft))
                if vm.document?.debtorType == .individu {
                    Button { env.review.merge() } label: { Label(Messages.t("M-305"), systemImage: "arrow.left.arrow.right") }
                        .buttonStyle(ChipButtonStyle())
                }
            } else if vm.justMerged {
                Button { env.review.undoMerge() } label: { Label(Messages.pair("M-306", 1), systemImage: "arrow.uturn.backward") }
                    .buttonStyle(ChipButtonStyle())
            }
            Spacer(minLength: 8)
            if let c = vm.check { CheckChip(check: c) }
            Button { env.review.goHome() } label: { Label(Messages.t("X-081"), systemImage: "house") }
                .buttonStyle(SecondaryButtonStyle(tint: Theme.accent)).fixedSize()
            Button { env.export.request() } label: {
                Label(env.export.exportButtonTitle, systemImage: "tablecells")
            }
            .buttonStyle(GoldButtonStyle())
            .disabled(env.export.isExporting)
            SettingsGearButton()
        }
    }

    // MARK: tiles

    func tiles(_ vm: ReviewViewModel) -> some View {
        let s = vm.summary
        return HStack(spacing: 12) {
            SummaryTile(label: Messages.t("X-020"), value: "\(s?.jumlahKreditur ?? 0)")
            SummaryTile(label: Messages.t("X-021"), value: Messages.shortRupiah(s?.totalOutstanding ?? 0))
            SummaryTile(label: Messages.t("X-022"), value: s?.kolTerburuk.map(String.init) ?? "-", highlight: (s?.kolTerburuk ?? 0) > 1)
            SummaryTile(label: Messages.t("X-023"), value: Messages.t((s?.restrukturisasi ?? false) ? "X-024" : "X-025"),
                        highlight: s?.restrukturisasi ?? false)
        }
    }

    // MARK: table

    static let columns: [(String, CGFloat?, Alignment)] = [
        ("X-030", 36, .leading), ("X-031", nil, .leading), ("X-032", 150, .leading), ("X-033", 120, .trailing),
        ("X-034", 120, .trailing), ("X-035", 76, .center), ("X-036", 44, .center)]

    func tableCard(_ vm: ReviewViewModel) -> some View {
        let facs = vm.facilities
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(Messages.t("X-026")).sectionLabelStyle()
                Text(verbatim: "· \(facs.count)").font(.callout).foregroundStyle(Theme.secondaryLabel)
                Spacer()
                if vm.openFlagCount > 0 {
                    Label(Messages.f("M-309", vm.openFlagCount), systemImage: "flag")
                        .font(.callout.weight(.semibold)).foregroundStyle(Theme.flag)
                        .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(Theme.flagBackground))
                }
                Button { env.review.moveToFlag(forward: false) } label: { Image(systemName: "chevron.left") }
                    .help(Messages.t("X-099")).accessibilityLabel(Messages.t("X-099"))
                Button { env.review.moveToFlag(forward: true) } label: { Image(systemName: "chevron.right") }
                    .help(Messages.t("X-098")).accessibilityLabel(Messages.t("X-098"))
            }
            .disabled(false)
            header
            ScrollView {
                LazyVStack(spacing: 0) {
                    if facs.isEmpty {
                        Text(Messages.t("M-319")).font(.callout).foregroundStyle(Theme.secondaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                    }
                    ForEach(Array(facs.enumerated()), id: \.element.id) { i, f in
                        row(f, number: i + 1, selected: vm.selectedFacilityID == f.id)
                    }
                    totalsRow(facs)
                }
            }
            ReviewLegend()
        }
        .card(padding: 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var header: some View {
        HStack(spacing: 8) {
            ForEach(Self.columns, id: \.0) { c in
                Text(Messages.t(c.0)).font(.caption.weight(.bold)).foregroundStyle(.white)
                    .frame(width: c.1, alignment: c.2).frame(maxWidth: c.1 == nil ? .infinity : nil, alignment: c.2)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.primary))
    }

    func row(_ f: Facility, number: Int, selected: Bool) -> some View {
        let flagged = f.isOpenFlag
        return HStack(spacing: 8) {
            cell("\(number)", 36, .leading)
            HStack(spacing: 6) {
                Text(f.namaBank).lineLimit(1)
                if flagged { Image(systemName: "flag.fill").font(.caption2).foregroundStyle(Theme.flag).accessibilityLabel(Messages.t("M-310")) }
                if !f.edited.isEmpty { Image(systemName: "pencil").font(.caption2).foregroundStyle(Theme.editedBorder).accessibilityLabel(Messages.t("M-311")) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            cell(f.jenisFasilitas.replacingOccurrences(of: "Kredit/Pembiayaan - ", with: ""), 150, .leading)
            amountCell(Messages.amount(f.plafond), edited: f.edited.contains(.plafond))
            amountCell(Messages.amount(f.outstanding), edited: f.edited.contains(.outstanding))
            cell(f.kolTerkini.map(String.init) ?? "", 76, .center)
            Button { env.review.select(f); env.review.openPage(f.page) } label: {
                Text("\(f.page)").underline().foregroundStyle(Theme.accent).font(.callout.weight(.semibold))
            }
            .buttonStyle(.plain).frame(width: 44)
            .help(Messages.dot("M-312", 1))
        }
        .font(.callout)
        .foregroundStyle(Theme.label)
        .padding(.horizontal, 8).padding(.vertical, 8)
        .background(flagged ? Theme.flagBackground : (number % 2 == 0 ? Theme.background.opacity(0.5) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(selected ? Theme.accent : .clear, lineWidth: 2))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line.opacity(0.6)).frame(height: 0.5) }
        .contentShape(Rectangle())
        .onTapGesture { env.review.select(f) }
    }

    func cell(_ s: String, _ w: CGFloat, _ a: Alignment) -> some View {
        Text(s).lineLimit(1).frame(width: w, alignment: a)
    }

    func amountCell(_ s: String, edited: Bool) -> some View {
        Text(s).font(Theme.amountSmall).lineLimit(1).frame(width: 120, alignment: .trailing)
            .padding(.horizontal, 3).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 3).fill(edited ? Theme.edited : .clear))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(edited ? Theme.editedBorder : .clear))
    }

    func totalsRow(_ facs: [Facility]) -> some View {
        let plafond = facs.reduce(Rupiah(0)) { $0 + ($1.plafond ?? 0) }
        let out = facs.reduce(Rupiah(0)) { $0 + ($1.outstanding ?? 0) }
        return HStack(spacing: 8) {
            Text("").frame(width: 36)
            Text(Messages.t("X-037")).font(.callout.weight(.bold)).frame(maxWidth: .infinity, alignment: .leading)
            Text("").frame(width: 150)
            Text(Messages.amount(plafond)).font(Theme.amountSmall.weight(.bold)).frame(width: 120, alignment: .trailing).padding(.horizontal, 3)
            Text(Messages.amount(out)).font(Theme.amountSmall.weight(.bold)).frame(width: 120, alignment: .trailing).padding(.horizontal, 3)
            Text("").frame(width: 76)
            Text("").frame(width: 44)
        }
        .foregroundStyle(Theme.label)
        .padding(.horizontal, 8).padding(.vertical, 9)
    }
}
