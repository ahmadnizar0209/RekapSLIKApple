// Screen 1, option C (wide): brand panel with the hero title and tiles; debtor type tiles; drop zone
// with "Buka iDeb" (or the red error card, Screen 6 option C); recent exports.
import SwiftUI
import UniformTypeIdentifiers
import SLIKEngine

struct StartScreenWide: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.start!
        GeometryReader { win in
        HStack(spacing: 0) {
            BrandPanel {
                // Logo at the top, the title in the middle, the tiles pinned to the bottom (owner layout).
                BrandHeader()
                Spacer(minLength: 40)
                // Two lines exactly ("Rekap SLIK:" / "Cepat dan Akurat"): shrink a little rather than wrap a third line.
                Text(Messages.t("M-101")).font(Theme.heroTitle).foregroundStyle(Theme.onBrand)
                    .lineLimit(2).minimumScaleFactor(0.75)
                Spacer(minLength: 40)
                HStack(alignment: .top, spacing: 12) {
                    HeroTile(value: Messages.t("X-001"), caption: Messages.t("X-002"))
                    HeroTile(value: Messages.t("X-003"), caption: Messages.t("X-004"))
                    if env.quota.isLimited {
                        HeroTile(value: "\(vm.exportsLeft)/\(AppConfig.weeklyLimit)", caption: Messages.t("X-006"))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                if env.quota.isLimited, env.purchase.canPurchase {
                    Button(Messages.t("X-126")) { env.settingsModel.buy() }
                        .buttonStyle(.plain).font(.callout.weight(.semibold)).foregroundStyle(Theme.onBrandGold)
                        .padding(.top, 12)
                }
            }
            // The brand panel grows with the window (a third of it, 400–560 pt) so the two halves stay in proportion.
            .frame(width: Self.panelWidth(for: win.size.width))

            GeometryReader { area in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(Messages.t("M-103")).sectionLabelStyle()
                    HStack(spacing: 14) {
                        ForEach(DebtorType.allCases, id: \.self) { t in
                            TypeTile(type: t, selected: vm.debtorType == t) { env.start.debtorType = t }
                        }
                    }
                    Text(Messages.t("M-106")).sectionLabelStyle().padding(.top, 14)
                    if let card = vm.errorCard {
                        ErrorCardView(card: card, chooseAnother: { env.start.chooseAnotherFile() }, update: { env.start.openAppStore() })
                        Text(card.text.countsNote).font(.caption).foregroundStyle(Theme.secondaryLabel)
                    } else {
                        dropZone(vm)
                    }
                    RecentExportsSection().padding(.top, 14)
                }
                .frame(maxWidth: Self.contentMaxWidth(for: area.size.width), alignment: .leading)
                .padding(.horizontal, 44).padding(.vertical, 40)
                // Centred both ways in the area right of the panel: no lopsided gap beside the panel and no
                // empty block under the column on a large window. Taller content still scrolls from the top.
                .frame(maxWidth: .infinity, minHeight: area.size.height, alignment: .center)
            }
            }
            .frame(maxWidth: .infinity)
            .background(Theme.background)
            .dropDestination(for: URL.self) { urls, _ in
                guard let u = urls.first(where: { $0.pathExtension.lowercased() == "pdf" }) ?? urls.first else { return false }
                env.start.open(u)
                return true
            } isTargeted: { env.start.isDropTargeted = $0 }
        }
        }
    }

    /// Widest the debtor tiles, drop zone and recent list get: about 70% of the area right of the panel
    /// (760–1040 pt), so on a big or full-screen window the column grows instead of floating in empty space.
    static func contentMaxWidth(for areaWidth: CGFloat) -> CGFloat {
        min(max(areaWidth * 0.7, 760), 1040)
    }

    static func panelWidth(for windowWidth: CGFloat) -> CGFloat {
        min(max(windowWidth * 0.33, 400), 560)
    }

    func dropZone(_ vm: StartViewModel) -> some View {
        HStack(spacing: 16) {
            Image(systemName: "arrow.up.to.line").font(.title2).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(Messages.dot("M-107", 0)).font(.title3.weight(.semibold)).foregroundStyle(Theme.label)
                Text(Messages.dot("M-107", 1)).font(.callout).foregroundStyle(Theme.secondaryLabel)
            }
            .frame(minWidth: 160, alignment: .leading)
            Spacer()
            Button { env.start.showImporter = true } label: { Label(Messages.t("M-106"), systemImage: "doc").lineLimit(1) }
                .buttonStyle(GoldButtonStyle())
                .fixedSize()   // never squeezed into vertical text
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: Theme.cornerRadius).fill(vm.isDropTargeted ? Theme.accentSoft : Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).stroke(Theme.accent.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
    }

    static func relative(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = AppLanguage.shared.locale
        f.unitsStyle = .full
        f.dateTimeStyle = .named
        return f.localizedString(for: d, relativeTo: Date())
    }
}
