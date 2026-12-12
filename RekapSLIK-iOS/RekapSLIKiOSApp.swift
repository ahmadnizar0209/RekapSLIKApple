// iOS / iPadOS entry point: one window whose root picks the wide layout (iPad, regular width: the shared
// Mac screens) or the compact layout (iPhone screens in RekapSLIK-iOS/Views); opens PDFs from the file
// picker, Files "Open in" and the share sheet; starts StoreKit and, for free users, AdMob; keeps the
// banner in its own slot at the bottom; and hosts the placeholder settings sheet (Buy / Restore) until M4.
import SwiftUI
import UniformTypeIdentifiers
import SLIKEngine

@main
struct RekapSLIKiOSApp: App {
    @State private var env: AppEnvironment
    @State private var entitlement: EntitlementService
    @State private var ads: AdsService

    init() {
        let store = EntitlementService(productID: AppConfig.iOSProductID)
        _entitlement = State(initialValue: store)
        _env = State(initialValue: AppEnvironment(platform: IOSPlatform(), quota: UnlimitedExportQuota(), purchase: store))
        _ads = State(initialValue: AdsService(purchase: store))
    }

    var body: some Scene {
        WindowGroup {
            IOSRootView()
                .environment(env)
                .environment(ads)
                .preferredColorScheme(env.settings.appearance == .light ? .light : (env.settings.appearance == .dark ? .dark : nil))
                .task {
                    await entitlement.start()
                    ads.startIfNeeded()
                }
                .onOpenURL { url in
                    guard env.router.screen != .processing else { return }
                    env.start.open(url)
                }
        }
    }
}

/// Current screen (wide or compact), pop-ups, the iPhone result screen and the bottom banner slot.
struct IOSRootView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.horizontalSizeClass) private var sizeClass

    var compact: Bool { sizeClass != .regular }

    var body: some View {
        @Bindable var start = env.start
        @Bindable var settings = env.settingsModel
        VStack(spacing: 0) {
            ZStack {
                if compact {
                    switch env.router.screen {
                    case .start: StartScreenCompact()
                    case .processing: ProcessingScreenCompact()
                    case .review: ReviewScreenCompact()
                    }
                    if let r = env.export.result { ExportResultScreen(outcome: r).transition(.move(edge: .bottom)) }
                } else {
                    switch env.router.screen {
                    case .start:
                        // iPad: the settings button (Buy / Restore) sits top-right of the start screen.
                        StartScreenWide().overlay(alignment: .topTrailing) {
                            Button { env.settingsModel.isPresented = true } label: {
                                Image(systemName: "gearshape").font(.title3).foregroundStyle(Theme.secondaryLabel).padding(20)
                            }
                            .accessibilityLabel(Messages.t("X-080"))
                        }
                    case .processing: ProcessingScreenWide()
                    case .review: ReviewScreenWide()
                    }
                }
                DialogHost(showsResultCard: !compact)
            }
            .frame(maxHeight: .infinity)
            AdBannerSlot()
        }
        .background(Theme.background.ignoresSafeArea())
        .fileImporter(isPresented: $start.showImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let u = urls.first { env.start.open(u) }
        }
        .sheet(isPresented: $settings.isPresented) { IOSSettingsPlaceholder().environment(env) }
    }
}

/// Placeholder settings (the full iPhone settings screen is M4): purchase status, "Hapus iklan",
/// "Pulihkan pembelian" and the version line.
struct IOSSettingsPlaceholder: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let vm = env.settingsModel!
        NavigationStack {
            List {
                Section {
                    Text(vm.statusText)
                    if !vm.isPaid {
                        Button(vm.buyButtonTitle) { env.settingsModel.buy() }
                            .disabled(!vm.canPurchase || vm.isPurchasing)
                    }
                    Button(Messages.t("M-608")) { env.settingsModel.restore() }
                        .disabled(vm.isRestoring)
                }
                Section {
                    Text(vm.versionText).font(.footnote).foregroundStyle(Theme.secondaryLabel)
                }
            }
            .navigationTitle(Messages.t("X-080"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Messages.t("M-515")) { dismiss() } } }
        }
        // Pop-ups raised from here (thank-you, failed, restore) show over the sheet.
        .overlay { DialogHost(showsResultCard: false) }
    }
}
