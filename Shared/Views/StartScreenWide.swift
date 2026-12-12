// Screen 1, option C (wide): brand panel with the hero title and tiles; debtor type tiles; drop zone
// with "Buka iDeb" (or the red error card, Screen 6 option C); recent exports.
import SwiftUI
import UniformTypeIdentifiers
import SLIKEngine

struct StartScreenWide: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.start!
        HStack(spacing: 0) {
            BrandPanel {
                // Logo at the top, the title in the middle, the tiles pinned to the bottom (owner layout).
                BrandHeader()
                Spacer(minLength: 40)
                Text(Messages.t("M-101")).font(Theme.heroTitle).foregroundStyle(Theme.onBrand)
                    .fixedSize(horizontal: false, vertical: true)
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
            .frame(width: 400)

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
                .padding(.horizontal, 44).padding(.vertical, 40)
                .frame(maxWidth: 760, alignment: .leading)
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
