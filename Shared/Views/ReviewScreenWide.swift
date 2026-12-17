// Screen 3, option C (wide): top bar (RS = home, name, gold Export; identity tabs, merge and check chip on a
// second row when the iDeb has more than one identity),
// summary tiles, the facility table with flag arrows, legend and totals, and the side panel.
import SwiftUI
import SLIKEngine

struct ReviewScreenWide: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.review!
        VStack(spacing: 14) {
            topBar(vm)
            if let mp = vm.multiPart { MultiPartNotice(part: mp.part, total: mp.total) }
            tiles(vm)
            HStack(alignment: .top, spacing: 14) {
                tableCard(vm)
                FacilityDetailPanel()
                    .frame(width: Metrics.panel)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        #if os(iOS)
        // iPad (and the iPad app on a Mac): the iDeb page floats over the review, movable and resizable.
        .overlay { FloatingPagePanel() }
        #endif
    }

    // MARK: top bar

    /// Identity tabs, merge or undo merge: shown on a second row, so they never squeeze the name or the buttons.
    func hasIdentityControls(_ vm: ReviewViewModel) -> Bool { vm.identityCount > 1 || vm.justMerged }

    func topBar(_ vm: ReviewViewModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button { env.review.goHome() } label: { BrandMark() }
                    .buttonStyle(.plain).help(Messages.t("X-081")).accessibilityLabel(Messages.t("X-081"))
                Text(vm.title).font(Theme.screenTitle).foregroundStyle(Theme.label).lineLimit(1)
                Spacer(minLength: 8)
                if !hasIdentityControls(vm), let c = vm.check { CheckChip(check: c).fixedSize() }
                // Beranda and Ekspor ke Excel at the same width and height (as on the iPhone): both take the
                // wider button's size.
                EqualWidthHStack(spacing: 10) {
                    Button { env.review.goHome() } label: {
                        Label(Messages.t("X-081"), systemImage: "house")
                            .lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
                    Button { env.export.request() } label: {
                        Label(env.export.exportButtonTitle, systemImage: "tablecells")
                            .lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(GoldButtonStyle())
                    .disabled(env.export.isExporting)
                }
                // iPad: the buttons keep their full size; a long debtor name is truncated first.
                .layoutPriority(Metrics.buttonsPriority)
                SettingsGearButton()
            }
            if hasIdentityControls(vm) { identityBar(vm) }
        }
    }

    /// Second top-bar row: identity dropdown, "Satu individu? Gabungkan" (Individu only) or undo merge, and the
    /// check chip. Every control keeps its natural one-line size.
    /// "Identitas 2 !": identities after the first are flagged, as the tabs were.
    func identityName(_ i: Int) -> String { Messages.f("M-304", i + 1) + (i > 0 ? " !" : "") }

    func identityBar(_ vm: ReviewViewModel) -> some View {
        HStack(spacing: 12) {
            if vm.identityCount > 1 {
                // A dropdown, so any number of identities fits in one control.
                Menu {
                    ForEach(0..<vm.identityCount, id: \.self) { i in
                        Button { env.review.selectIdentity(i) } label: {
                            if vm.selectedIdentity == i {
                                Label(identityName(i), systemImage: "checkmark")
                            } else {
                                Text(identityName(i))
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "person.2")
                        Text(identityName(vm.selectedIdentity)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    }
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.primary)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Theme.accentSoft))
                }
                .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain)
                .fixedSize()
                if vm.document?.debtorType == .individu {
                    Button { env.review.merge() } label: { Label(Messages.t("M-305"), systemImage: "arrow.left.arrow.right").lineLimit(1) }
                        .buttonStyle(ChipButtonStyle()).fixedSize()
                }
            } else if vm.justMerged {
                Button { env.review.undoMerge() } label: { Label(Messages.pair("M-306", 1), systemImage: "arrow.uturn.backward").lineLimit(1) }
                    .buttonStyle(ChipButtonStyle()).fixedSize()
            }
            Spacer(minLength: 8)
            if let c = vm.check { CheckChip(check: c).fixedSize() }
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

    /// The table shows columns of the Excel "Rincian Fasilitas" (the same for Individu and Badan Usaha), in the
    /// Excel order and without sideways scrolling. `required` columns are always shown (Kol Terburuk and Flag
    /// Restrukturisasi are mandatory); `optional` ones are added in this order while the window leaves the Bank
    /// column at least `bankComfort` wide. Restruktur Ke- and Jaminan stay in the side panel only.
    /// On the iPad, Jenis Fasilitas is left out (it is in the side panel), so the required columns fit the
    /// narrowest wide window (1000 pt) without clipping.
    #if os(iOS)
    static let required: [FacilityColumn] = [.no, .namaBank, .plafond, .outstanding,
                                             .kolTerburuk, .kolTerkini, .flagRestrukturisasi, .halaman]
    #else
    static let required: [FacilityColumn] = [.no, .namaBank, .plafond, .outstanding, .jenisFasilitas,
                                             .kolTerburuk, .kolTerkini, .flagRestrukturisasi, .halaman]
    #endif
    static let optional: [FacilityColumn] = [.pricing, .tanggalJatuhTempo, .tenor, .tanggalAkadTermuda, .kegunaan]

    /// The columns shown and the Jenis Fasilitas width for one table width.
    struct TableColumns {
        var list: [FacilityColumn]
        var jenis: CGFloat
        func width(_ c: FacilityColumn) -> CGFloat? { c == .jenisFasilitas ? jenis : Metrics.width(c) }
    }

    /// Columns that fit in `width` (the table's width), in Excel order. Room left over beyond the Bank
    /// column's comfortable width is shared with Jenis Fasilitas (up to `jenisExtra` more), so long facility
    /// types such as "Garansi Yang Diberikan - Performance Bond" are not cut off.
    static func columns(fitting width: CGFloat) -> TableColumns {
        var shown = Set(required)
        for c in optional {
            let trial = shown.union([c])
            guard fixedWidth(trial) + Metrics.bankComfort <= width else { break }
            shown = trial
        }
        let spare = max(0, width - fixedWidth(shown) - Metrics.bankComfort)
        return TableColumns(list: FacilityColumn.allCases.filter(shown.contains),
                            jenis: Metrics.jenis + min(Metrics.jenisExtra, (spare / 2).rounded(.down)))
    }

    /// Width of everything but the Bank column: fixed columns, gaps and row padding.
    static func fixedWidth(_ cols: Set<FacilityColumn>) -> CGFloat {
        cols.compactMap { Metrics.width($0) }.reduce(0, +) + Metrics.spacing * CGFloat(max(cols.count - 1, 0)) + Metrics.rowPad * 2
    }

    /// Column widths and fonts. The Mac widths are set so that all required columns fit at the smallest
    /// window (1100 pt: about 680 pt for the table) with the Bank column at its minimum. The iPad (landscape)
    /// uses its own values, because iOS text styles are larger (footnote 13 pt vs callout 12 pt on the Mac).
    /// Header labels take up to two lines in dark emerald; long bank names wrap to two lines and facility
    /// types to three, instead of being cut off.
    enum Metrics {
        /// Dark emerald in both appearances, so the white header text stays readable in dark mode
        /// (Theme.primary turns pale green in dark mode); same as the Excel output.
        static let headerFill = Color(light: 0x0F5132, dark: 0x0F5132)
        static let headerLines = 2, totalsLines = 1, textLines = 2, jenisLines = 3
        static let scale: CGFloat = 0.85
        static let spacing: CGFloat = 6, rowPad: CGFloat = 8
        #if os(iOS)
        static let no: CGFloat = 26, bankMin: CGFloat = 80, bankComfort: CGFloat = 170, amount: CGFloat = 104,
                    pricing: CGFloat = 64, kegunaan: CGFloat = 110, jenis: CGFloat = 120, date: CGFloat = 88,
                    tenor: CGFloat = 52, kol: CGFloat = 50, flagR: CGFloat = 84, hal: CGFloat = 32
        static let cellPad: CGFloat = 0, jenisExtra: CGFloat = 80
        /// Side panel width. At the narrowest wide window (1000 pt) this leaves 602 pt for the table, and the
        /// required columns need 588 pt (Bank at its minimum).
        static let panel: CGFloat = 320, buttonsPriority: Double = 1
        static let rowFont = Font.footnote
        static let amountFont = Font.footnote.monospacedDigit()
        static let headerFont = Font.caption.weight(.bold)
        #else
        static let no: CGFloat = 26, bankMin: CGFloat = 80, bankComfort: CGFloat = 180, amount: CGFloat = 100,
                    pricing: CGFloat = 64, kegunaan: CGFloat = 110, jenis: CGFloat = 104, date: CGFloat = 84,
                    tenor: CGFloat = 50, kol: CGFloat = 46, flagR: CGFloat = 72, hal: CGFloat = 34
        static let cellPad: CGFloat = 2, jenisExtra: CGFloat = 80
        static let panel: CGFloat = 340, buttonsPriority: Double = 0
        static let rowFont = Font.callout
        static let amountFont = Theme.amountSmall
        static let headerFont = Font.caption.weight(.bold)
        #endif

        /// Fixed width of a column, padding included; nil for the Bank column, which takes the rest.
        static func width(_ c: FacilityColumn) -> CGFloat? {
            switch c {
            case .no: no
            case .namaBank: nil
            case .plafond, .outstanding: amount
            case .pricing: pricing
            case .kegunaan: kegunaan
            case .jenisFasilitas: jenis
            case .tanggalAkadTermuda, .tanggalJatuhTempo: date
            case .tenor: tenor
            case .kolTerburuk, .kolTerkini: kol
            case .flagRestrukturisasi: flagR
            case .restrukturKe: 60
            case .jaminan: 180
            case .halaman: hal
            }
        }
    }

    static func label(_ c: FacilityColumn) -> String {
        switch c {
        case .no: "X-030"
        case .namaBank: "X-031"
        case .plafond: "X-033"
        case .outstanding: "X-034"
        case .pricing: "X-042"
        case .kegunaan: "X-047"
        case .jenisFasilitas: "X-032"
        case .tanggalAkadTermuda: "X-041"
        case .tanggalJatuhTempo: "X-048"
        case .tenor: "X-043"
        case .kolTerburuk: "X-038"
        case .kolTerkini: "X-035"
        case .flagRestrukturisasi: "X-039"
        case .restrukturKe: "X-045"
        case .jaminan: "X-046"
        case .halaman: "X-036"
        }
    }

    /// Alignment as in the Excel output (amounts right, short values centred, text left).
    static func alignment(_ c: FacilityColumn) -> Alignment {
        switch c {
        case .no, .namaBank, .kegunaan, .jenisFasilitas, .jaminan: .leading
        case .plafond, .outstanding: .trailing
        default: .center
        }
    }

    static func textAlignment(_ c: FacilityColumn) -> TextAlignment {
        switch alignment(c) {
        case .trailing: .trailing
        case .center: .center
        default: .leading
        }
    }

    static func value(_ f: Facility, _ c: FacilityColumn, number: Int) -> String {
        switch c {
        case .no: "\(number)"
        case .namaBank: f.namaBank
        case .plafond: Messages.amount(f.plafond)
        case .outstanding: Messages.amount(f.outstanding)
        case .pricing: Messages.percent(f.pricing)
        case .kegunaan: f.kegunaan
        case .jenisFasilitas: f.jenisFasilitas.replacingOccurrences(of: "Kredit/Pembiayaan - ", with: "")
        case .tanggalAkadTermuda: Messages.date(f.tanggalAkadTermuda)
        case .tanggalJatuhTempo: Messages.date(f.tanggalJatuhTempo)
        case .tenor: f.tenor.map(String.init) ?? ""
        case .kolTerburuk: f.kolTerburuk.map(String.init) ?? ""
        case .kolTerkini: f.kolTerkini.map(String.init) ?? ""
        case .flagRestrukturisasi:
            f.flagRestrukturisasi == "Ya" ? Messages.t("X-024") : f.flagRestrukturisasi == "Tidak" ? Messages.t("X-025") : f.flagRestrukturisasi
        case .restrukturKe: f.restrukturKe.map(String.init) ?? ""
        case .jaminan: f.jaminan ?? ""
        case .halaman: "\(f.page)"
        }
    }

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
            // The columns shown depend on the table's width (see `columns(fitting:)`).
            GeometryReader { geo in
                let cols = Self.columns(fitting: geo.size.width)
                VStack(alignment: .leading, spacing: 10) {
                    header(cols)
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if facs.isEmpty {
                                Text(Messages.t("M-319")).font(.callout).foregroundStyle(Theme.secondaryLabel)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            }
                            ForEach(Array(facs.enumerated()), id: \.element.id) { i, f in
                                row(f, cols, number: i + 1, selected: vm.selectedFacilityID == f.id)
                            }
                            totalsRow(facs, cols)
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            }
            ReviewLegend()
        }
        .card(padding: 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func header(_ cols: TableColumns) -> some View {
        HStack(spacing: Metrics.spacing) {
            ForEach(cols.list, id: \.self) { c in
                let w = cols.width(c)
                Text(Messages.t(Self.label(c))).font(Metrics.headerFont).foregroundStyle(.white)
                    .lineLimit(Metrics.headerLines).minimumScaleFactor(Metrics.scale)
                    .multilineTextAlignment(Self.textAlignment(c))
                    .padding(.horizontal, Metrics.cellPad)
                    .frame(width: w, alignment: Self.alignment(c))
                    .frame(minWidth: w == nil ? Metrics.bankMin : nil, maxWidth: w == nil ? .infinity : nil, alignment: Self.alignment(c))
            }
        }
        .padding(.horizontal, Metrics.rowPad).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 4).fill(Metrics.headerFill))
    }

    func row(_ f: Facility, _ cols: TableColumns, number: Int, selected: Bool) -> some View {
        let flagged = f.isOpenFlag
        return HStack(spacing: Metrics.spacing) {
            ForEach(cols.list, id: \.self) { c in rowCell(f, c, cols, number: number, flagged: flagged) }
        }
        .font(Metrics.rowFont)
        .foregroundStyle(Theme.label)
        .padding(.horizontal, Metrics.rowPad).padding(.vertical, 8)
        .background(flagged ? Theme.flagBackground : (number % 2 == 0 ? Theme.background.opacity(0.5) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(selected ? Theme.accent : .clear, lineWidth: 2))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line.opacity(0.6)).frame(height: 0.5) }
        .contentShape(Rectangle())
        .onTapGesture { env.review.select(f) }
    }

    @ViewBuilder
    func rowCell(_ f: Facility, _ c: FacilityColumn, _ cols: TableColumns, number: Int, flagged: Bool) -> some View {
        switch c {
        case .namaBank:
            HStack(spacing: 6) {
                Text(f.namaBank).lineLimit(Metrics.textLines)
                if flagged { Image(systemName: "flag.fill").font(.caption2).foregroundStyle(Theme.flag).accessibilityLabel(Messages.t("M-310")) }
                if !f.edited.isEmpty { Image(systemName: "pencil").font(.caption2).foregroundStyle(Theme.editedBorder).accessibilityLabel(Messages.t("M-311")) }
            }
            .padding(.horizontal, Metrics.cellPad)
            .frame(minWidth: Metrics.bankMin, maxWidth: .infinity, alignment: .leading)
        case .halaman:
            Button { env.review.select(f); env.review.openPage(f.page) } label: {
                Text("\(f.page)").underline().foregroundStyle(Theme.accent).font(Metrics.rowFont.weight(.semibold))
            }
            .buttonStyle(.plain).frame(width: Metrics.hal)
            .help(Messages.dot("M-312", 1))
        default:
            let numeric = [FacilityColumn.plafond, .outstanding, .pricing, .tenor, .restrukturKe].contains(c)
            let edited = f.edited.contains(c)
            // An empty Tanggal Akad Termuda is highlighted as in the Excel output, until it is filled in.
            let akadMissing = c == .tanggalAkadTermuda && f.flags.contains(.akadEmpty) && f.tanggalAkadTermuda == nil
            Text(Self.value(f, c, number: number))
                .font(numeric ? Metrics.amountFont : Metrics.rowFont)
                .lineLimit(numeric ? 1 : c == .jenisFasilitas ? Metrics.jenisLines : Metrics.textLines)
                .minimumScaleFactor(numeric ? Metrics.scale : 1)
                .multilineTextAlignment(Self.textAlignment(c))
                .padding(.horizontal, Metrics.cellPad).padding(.vertical, 2)
                .frame(width: cols.width(c), alignment: Self.alignment(c))
                .background(RoundedRectangle(cornerRadius: 3).fill(edited ? Theme.edited : akadMissing ? Theme.flagBackground : .clear))
                .overlay(RoundedRectangle(cornerRadius: 3).stroke(edited ? Theme.editedBorder : akadMissing ? Theme.flag : .clear))
                .help(numeric ? "" : Self.value(f, c, number: number))
        }
    }

    func totalsRow(_ facs: [Facility], _ cols: TableColumns) -> some View {
        let plafond = facs.reduce(Rupiah(0)) { $0 + ($1.plafond ?? 0) }
        let out = facs.reduce(Rupiah(0)) { $0 + ($1.outstanding ?? 0) }
        return HStack(spacing: Metrics.spacing) {
            ForEach(cols.list, id: \.self) { c in
                switch c {
                case .namaBank:
                    Text(Messages.t("X-037")).font(Metrics.rowFont.weight(.bold)).padding(.horizontal, Metrics.cellPad)
                        .frame(minWidth: Metrics.bankMin, maxWidth: .infinity, alignment: .leading)
                case .plafond, .outstanding:
                    Text(Messages.amount(c == .plafond ? plafond : out)).font(Metrics.amountFont.weight(.bold))
                        .lineLimit(Metrics.totalsLines).minimumScaleFactor(Metrics.scale)
                        .padding(.horizontal, Metrics.cellPad)
                        .frame(width: cols.width(c), alignment: .trailing)
                default:
                    Color.clear.frame(width: cols.width(c), height: 1)
                }
            }
        }
        .foregroundStyle(Theme.label)
        .padding(.horizontal, Metrics.rowPad).padding(.vertical, 9)
    }
}

/// Lays its views out in a row, each as wide and as tall as the largest one. When the row is offered less
/// room than that, the room is shared out equally.
struct EqualWidthHStack: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let gaps = spacing * CGFloat(subviews.count - 1)
        let natural = (sizes.map(\.width).max() ?? 0) * CGFloat(subviews.count) + gaps
        return CGSize(width: min(natural, proposal.width ?? natural), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let width = max(0, (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count))
        var x = bounds.minX
        for v in subviews {
            v.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}
