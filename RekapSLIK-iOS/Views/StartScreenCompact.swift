// iPhone start screen (Screen 1, option C, compact): emerald header "Rekap SLIK: Akurat dan Cepat",
// Pilih Jenis Debitur tiles, gold "Buka iDeb" with the share hint (M-108) or the inline error card,
// and the recent exports. The banner slot sits below the screen (RekapSLIKiOSApp).
import SwiftUI
import SLIKEngine

struct StartScreenCompact: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        let vm = env.start!
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        BrandHeader()
                        Spacer()
                        Button { env.settingsModel.isPresented = true } label: {
                            Image(systemName: "gearshape").font(.title3).foregroundStyle(Theme.onBrand)
                        }
                        .accessibilityLabel(Messages.t("X-080"))
                    }
                    Text(Messages.t("M-101")).font(.largeTitle.weight(.bold)).foregroundStyle(Theme.onBrand)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 18)
                }
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 26)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.brandGradient.ignoresSafeArea(edges: .top))

                VStack(alignment: .leading, spacing: 12) {
                    Text(Messages.t("M-103")).sectionLabelStyle()
                    HStack(spacing: 10) {
                        ForEach(DebtorType.allCases, id: \.self) { t in
                            TypeTile(type: t, selected: vm.debtorType == t) { env.start.debtorType = t }
                        }
                    }
                    if let card = vm.errorCard {
                        ErrorCardView(card: card, chooseAnother: { env.start.chooseAnotherFile() }, update: { env.start.openAppStore() })
                            .padding(.top, 6)
                    } else {
                        Button { env.start.showImporter = true } label: {
                            Label(Messages.t("M-106"), systemImage: "doc").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GoldButtonStyle())
                        .padding(.top, 6)
                        Text(Messages.t("M-108")).font(.footnote).foregroundStyle(Theme.secondaryLabel)
                            .frame(maxWidth: .infinity)
                    }
                    Text(Messages.t("M-109")).sectionLabelStyle().padding(.top, 14)
                    if vm.recentExports.isEmpty {
                        Text(Messages.t("X-007")).font(.callout).foregroundStyle(Theme.secondaryLabel)
                    } else {
                        ForEach(vm.recentExports.prefix(5)) { r in
                            Button { env.start.showRecent(r) } label: {
                                FileCard(systemImage: "tablecells", name: r.fileName,
                                         detail: Messages.typeName(r.debtorType) + " · " + StartScreenWide.relative(r.date))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(20)
            }
        }
        .background(Theme.background)
    }
}
