// Screen 5 (revised), compact: the iPhone (and iPad portrait) settings sheet. Green header "Pengaturan"
// with "Selesai" and the RekapSLIK line (Gratis dengan iklan / Tanpa iklan); Hapus iklan (Beli) and
// Pulihkan pembelian while free; Bahasa (ID | EN) and Tampilan (Terang | Gelap); Riwayat ekspor with
// "Kosongkan" (the list only, never the Excel files) and the on-device line; the version at the bottom.
import SwiftUI
import SLIKEngine

struct SettingsScreenCompact: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var scheme
    var close: () -> Void
    @State private var confirmClear = false

    var body: some View {
        let vm = env.settingsModel!
        VStack(spacing: 0) {
            header(vm)
            ScrollView {
                VStack(spacing: 14) {
                    if !vm.isPaid {
                        SettingsGroup {
                            SettingsRow(title: vm.buyRowTitle, subtitle: vm.buyRowDetail) {
                                Button(Messages.t("X-154")) { env.settingsModel.buy() }
                                    .buttonStyle(GoldButtonStyle()).fixedSize()
                                    .disabled(!vm.canPurchase || vm.isPurchasing)
                            }
                            Divider()
                            SettingsRow(title: Messages.t("M-608")) {
                                Button(Messages.t("X-146")) { env.settingsModel.restore() }
                                    .buttonStyle(.plain).font(.callout.weight(.semibold)).foregroundStyle(Theme.accent)
                                    .disabled(vm.isRestoring)
                            }
                        }
                    }
                    SettingsGroup {
                        SettingsRow(title: Messages.t("X-148")) {
                            SegmentPicker(options: SettingsChoices.languages(short: true), selection: SettingsChoices.language(vm))
                        }
                        Divider()
                        SettingsRow(title: Messages.t("X-136")) {
                            SegmentPicker(options: SettingsChoices.appearances, selection: SettingsChoices.appearance(vm, scheme: scheme))
                        }
                    }
                    SettingsGroup {
                        SettingsRow(title: Messages.t("X-149"), subtitle: Messages.f("X-150", vm.recentExports.count)) {
                            Button(Messages.t("X-157")) { confirmClear = true }
                                .buttonStyle(.plain).font(.callout.weight(.semibold)).foregroundStyle(Theme.accent)
                                .disabled(vm.recentExports.isEmpty)
                        }
                        Divider()
                        Text(Messages.t("X-151")).font(.caption).foregroundStyle(Theme.secondaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14).padding(.vertical, 11)
                    }
                    SettingsLinks()
                    Text(vm.versionLine).font(.caption).foregroundStyle(Theme.secondaryLabel)
                        .padding(.top, 4)
                }
                .padding(16)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .alert(Messages.t("X-123"), isPresented: $confirmClear) {
            Button(Messages.t("X-125"), role: .destructive) { env.start.clearRecent() }
            Button(Messages.t("M-207"), role: .cancel) {}
        } message: {
            Text(Messages.t("X-124"))
        }
    }

    func header(_ vm: SettingsViewModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(Messages.t("X-080")).font(.title2.weight(.bold)).foregroundStyle(Theme.onBrand)
                Spacer()
                Button(Messages.t("M-515"), action: close)
                    .buttonStyle(.plain).font(.callout.weight(.semibold)).foregroundStyle(Theme.onBrand)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().stroke(.white.opacity(0.5)))
            }
            HStack(spacing: 10) {
                BrandMark(size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: AppConfig.appName).font(.callout.weight(.bold)).foregroundStyle(Theme.onBrand)
                    Text(vm.shortStatusText).font(.caption).foregroundStyle(Theme.onBrandSecondary)
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brandGradient.ignoresSafeArea(edges: .top))
    }
}
