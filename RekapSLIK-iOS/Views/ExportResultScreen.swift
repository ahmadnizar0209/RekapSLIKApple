// iPhone result screen (Screen 4, option B): emerald panel with the gold tick and "Rekap tersimpan",
// the file name and place, the M-511 summary, Simpan ke File / Bagikan / Buka di Excel, and Selesai.
import SwiftUI
import SLIKEngine

struct ExportResultScreen: View {
    @Environment(AppEnvironment.self) private var env
    var outcome: ExportOutcome
    @State private var exporting = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                Image(systemName: "checkmark").font(.largeTitle.weight(.bold)).foregroundStyle(Theme.buttonGoldText)
                    .frame(width: 76, height: 76).background(Circle().fill(Theme.onBrandGold))
                Text(Messages.t("M-510")).font(.title.weight(.bold)).foregroundStyle(Theme.onBrand)
                Text(Messages.f("M-511", outcome.facilityCount, outcome.flaggedCount, outcome.editedCount, checkWord))
                    .font(.footnote).foregroundStyle(Theme.onBrandSecondary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24).padding(.top, 40).padding(.bottom, 30)
            .frame(maxWidth: .infinity)
            .background(Theme.brandGradient.ignoresSafeArea(edges: .top))

            ScrollView {
                VStack(spacing: 12) {
                    FileCard(systemImage: "tablecells", name: outcome.fileName, detail: outcome.folderDisplayName)
                    Button { exporting = true } label: { Label(Messages.t("X-107"), systemImage: "folder").frame(maxWidth: .infinity) }
                        .buttonStyle(GoldButtonStyle())
                    HStack(spacing: 10) {
                        Button { env.export.share() } label: { Label(Messages.t("M-514"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                            .buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
                        Button { env.export.openInSpreadsheet() } label: { Label(Messages.t("M-512"), systemImage: "tablecells").frame(maxWidth: .infinity) }
                            .buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
                    }
                    Button { env.export.done() } label: { Text(Messages.t("M-515")).frame(maxWidth: .infinity) }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, 8)
                }
                .padding(20)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .fileExporter(isPresented: $exporting, document: XlsxExportFile(url: outcome.url), contentType: .xlsx,
                      defaultFilename: outcome.fileName) { _ in env.export.goHome() }
    }

    var checkWord: String {
        switch outcome.check {
        case .cocok: Messages.t("X-065")
        case .selisih: Messages.t("X-064")
        case .notAvailable: "-"
        }
    }
}
