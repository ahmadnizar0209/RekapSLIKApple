// Screen 4, option A: "Rekap tersimpan" card over the review: file, four tiles, Open in Excel /
// Show in Finder / Share, the weekly quota line (macOS free version) and Done.
import SwiftUI
import SLIKEngine

struct ExportResultCard: View {
    @Environment(AppEnvironment.self) private var env
    var outcome: ExportOutcome

    var body: some View {
        let vm = env.export!
        VStack(spacing: 14) {
            Image(systemName: "checkmark").font(.title.weight(.bold)).foregroundStyle(.white)
                .frame(width: 60, height: 60).background(Circle().fill(Theme.accent))
            Text(Messages.t("M-510")).font(.title2.weight(.bold)).foregroundStyle(Theme.label)
            FileCard(systemImage: "tablecells", name: outcome.fileName, detail: outcome.folderDisplayName)
            HStack(spacing: 8) {
                tile("\(outcome.facilityCount)", Messages.t("X-060"))
                tile("\(outcome.flaggedCount)", Messages.t("X-061"))
                tile("\(outcome.editedCount)", Messages.t("X-062"))
                tile(outcome.check == .cocok ? Messages.t("X-065") : (outcome.check == .selisih ? Messages.t("X-064") : "-"), Messages.t("X-063"))
            }
            HStack(spacing: 8) {
                Button { env.export.openInSpreadsheet() } label: { Label(Messages.t("M-512"), systemImage: "tablecells").frame(maxWidth: .infinity) }
                    .buttonStyle(GoldButtonStyle())
                Button { env.export.showInFileBrowser() } label: { Label(Messages.showInFiles, systemImage: "folder") }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
                Button { env.export.share() } label: { Label(Messages.t("M-514"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .buttonStyle(SecondaryButtonStyle(tint: Theme.accent))
            }
            if vm.isLimited {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: Double(vm.exportsLeft), total: Double(AppConfig.weeklyLimit)).tint(Theme.accent)
                    Text(Messages.f("M-516", vm.exportsLeft)).font(.caption).foregroundStyle(Theme.secondaryLabel)
                }
                if vm.canPurchase {
                    Button(Messages.t("M-517")) { env.settingsModel.buy() }
                        .buttonStyle(.plain).font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: Theme.smallRadius).fill(Theme.accentSoft))
            }
            Button(Messages.t("M-515")) { env.export.done() }
                .buttonStyle(SecondaryButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .padding(24)
        .frame(width: 480)
        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface))
        .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
    }

    func tile(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(Theme.primary)
            Text(caption).font(.caption2).foregroundStyle(Theme.secondaryLabel)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Theme.smallRadius).stroke(Theme.line))
    }
}
