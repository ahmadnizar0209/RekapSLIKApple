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

    /// Column widths and fonts. The Mac values are the original ones; the iPad (landscape) uses its own,
    /// because iOS text styles are larger (callout 16 pt vs 12 pt on the Mac) and the iPad table card is
    /// narrower, which squeezed the flexible Bank column to nothing and wrapped the header labels.
    enum Metrics {
        #if os(iOS)
        static let no: CGFloat = 28, jenis: CGFloat = 136, amount: CGFloat = 108, kol: CGFloat = 56, hal: CGFloat = 32
        static let amountPad: CGFloat = 0
        static let bankMin: CGFloat? = 80
        static let headerAmount: CGFloat = 108
        static let rowFont = Font.footnote
        static let amountFont = Font.footnote.monospacedDigit()
        static let headerFont = Font.caption.weight(.bold)
        static let textLines = 2
        static let headerLines: Int? = 1, totalsLines: Int? = 1, scale: CGFloat = 0.85
        /// Dark emerald in both appearances, so the white header text stays readable in dark mode
        /// (as on the Mac in light mode and in the Excel output).
        static let headerFill = Color(light: 0x0F5132, dark: 0x0F5132)
        #else
        static let no: CGFloat = 36, jenis: CGFloat = 150, amount: CGFloat = 120, kol: CGFloat = 76, hal: CGFloat = 44
        static let amountPad: CGFloat = 3
        static let bankMin: CGFloat? = nil
        static let headerAmount: CGFloat = 120
        static let rowFont = Font.callout
        static let amountFont = Theme.amountSmall
        static let headerFont = Font.caption.weight(.bold)
        static let textLines = 1
        static let headerLines: Int? = nil, totalsLines: Int? = nil, scale: CGFloat = 1
        static let headerFill = Theme.primary
        #endif
    }

    static let columns: [(String, CGFloat?, Alignment)] = [
        ("X-030", Metrics.no, .leading), ("X-031", nil, .leading), ("X-032", Metrics.jenis, .leading),
        ("X-033", Metrics.headerAmount, .trailing), ("X-034", Metrics.headerAmount, .trailing),
        ("X-035", Metrics.kol, .center), ("X-036", Metrics.hal, .center)]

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
                Text(Messages.t(c.0)).font(Metrics.headerFont).foregroundStyle(.white)
                    .lineLimit(Metrics.headerLines).minimumScaleFactor(Metrics.scale)
                    .frame(width: c.1, alignment: c.2)
                    .frame(minWidth: c.1 == nil ? Metrics.bankMin : nil, maxWidth: c.1 == nil ? .infinity : nil, alignment: c.2)
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 4).fill(Metrics.headerFill))
    }

    func row(_ f: Facility, number: Int, selected: Bool) -> some View {
        let flagged = f.isOpenFlag
        return HStack(spacing: 8) {
            cell("\(number)", Metrics.no, .leading)
            HStack(spacing: 6) {
                Text(f.namaBank).lineLimit(Metrics.textLines)
                if flagged { Image(systemName: "flag.fill").font(.caption2).foregroundStyle(Theme.flag).accessibilityLabel(Messages.t("M-310")) }
                if !f.edited.isEmpty { Image(systemName: "pencil").font(.caption2).foregroundStyle(Theme.editedBorder).accessibilityLabel(Messages.t("M-311")) }
            }
            .frame(minWidth: Metrics.bankMin, maxWidth: .infinity, alignment: .leading)
            cell(f.jenisFasilitas.replacingOccurrences(of: "Kredit/Pembiayaan - ", with: ""), Metrics.jenis, .leading,
                 lines: Metrics.textLines)
            amountCell(Messages.amount(f.plafond), edited: f.edited.contains(.plafond))
            amountCell(Messages.amount(f.outstanding), edited: f.edited.contains(.outstanding))
            cell(f.kolTerkini.map(String.init) ?? "", Metrics.kol, .center)
            Button { env.review.select(f); env.review.openPage(f.page) } label: {
                Text("\(f.page)").underline().foregroundStyle(Theme.accent).font(Metrics.rowFont.weight(.semibold))
            }
            .buttonStyle(.plain).frame(width: Metrics.hal)
            .help(Messages.dot("M-312", 1))
        }
        .font(Metrics.rowFont)
        .foregroundStyle(Theme.label)
        .padding(.horizontal, 8).padding(.vertical, 8)
        .background(flagged ? Theme.flagBackground : (number % 2 == 0 ? Theme.background.opacity(0.5) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(selected ? Theme.accent : .clear, lineWidth: 2))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line.opacity(0.6)).frame(height: 0.5) }
        .contentShape(Rectangle())
        .onTapGesture { env.review.select(f) }
    }

    func cell(_ s: String, _ w: CGFloat, _ a: Alignment, lines: Int = 1) -> some View {
        Text(s).lineLimit(lines).frame(width: w, alignment: a)
    }

    func amountCell(_ s: String, edited: Bool) -> some View {
        Text(s).font(Metrics.amountFont).lineLimit(1).minimumScaleFactor(Metrics.scale).frame(width: Metrics.amount, alignment: .trailing)
            .padding(.horizontal, Metrics.amountPad).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 3).fill(edited ? Theme.edited : .clear))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(edited ? Theme.editedBorder : .clear))
    }

    func totalsRow(_ facs: [Facility]) -> some View {
        let plafond = facs.reduce(Rupiah(0)) { $0 + ($1.plafond ?? 0) }
        let out = facs.reduce(Rupiah(0)) { $0 + ($1.outstanding ?? 0) }
        return HStack(spacing: 8) {
            Text("").frame(width: Metrics.no)
            Text(Messages.t("X-037")).font(Metrics.rowFont.weight(.bold)).frame(minWidth: Metrics.bankMin, maxWidth: .infinity, alignment: .leading)
            Text("").frame(width: Metrics.jenis)
            Text(Messages.amount(plafond)).font(Metrics.amountFont.weight(.bold)).lineLimit(Metrics.totalsLines).minimumScaleFactor(Metrics.scale)
                .frame(width: Metrics.amount, alignment: .trailing).padding(.horizontal, Metrics.amountPad)
            Text(Messages.amount(out)).font(Metrics.amountFont.weight(.bold)).lineLimit(Metrics.totalsLines).minimumScaleFactor(Metrics.scale)
                .frame(width: Metrics.amount, alignment: .trailing).padding(.horizontal, Metrics.amountPad)
            Text("").frame(width: Metrics.kol)
            Text("").frame(width: Metrics.hal)
        }
        .foregroundStyle(Theme.label)
        .padding(.horizontal, 8).padding(.vertical, 9)
    }
}
