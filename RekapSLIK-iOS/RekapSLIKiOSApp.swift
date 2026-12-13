// iOS / iPadOS entry point: one window whose root picks the wide layout (iPad, regular width: the shared
// Mac screens) or the compact layout (iPhone screens in RekapSLIK-iOS/Views); opens PDFs from the file
// picker, Files "Open in" and the share sheet; starts StoreKit and, for free users, AdMob; keeps the
// banner in its own slot at the bottom; and hosts the settings sheet (Screen 5).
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
                .environment(\.locale, AppLanguage.shared.locale)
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

    /// iPad rule (owner): portrait, or a window too narrow for the two-column screens, uses the iPhone
    /// layout; landscape with room uses the Mac layout. iPhone is always compact.
    static let wideMinWidth: CGFloat = 1000
    func isCompact(_ size: CGSize) -> Bool {
        sizeClass != .regular || size.width <= size.height || size.width < Self.wideMinWidth
    }

    var body: some View {
        GeometryReader { geo in content(compact: isCompact(geo.size)) }
    }

    func content(compact: Bool) -> some View {
        @Bindable var start = env.start
        @Bindable var settings = env.settingsModel
        return VStack(spacing: 0) {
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
        .sheet(isPresented: $settings.isPresented) {
            // Same layout rule as the screens: iPhone / iPad portrait compact, iPad landscape wide.
            Group {
                if compact {
                    SettingsScreenCompact(close: { env.settingsModel.isPresented = false })
                } else {
                    SettingsWindowView(close: { env.settingsModel.isPresented = false })
                        .presentationSizing(.page)
                }
            }
            // Pop-ups raised from settings (thank-you, failed, restore) show over the sheet.
            .overlay { DialogHost(showsResultCard: false) }
            // After the overlay, so DialogHost gets AppEnvironment too: when the iPad app runs on a Mac,
            // the sheet does not inherit it from the window and DialogHost stopped the app on open.
            .environment(env)
            .environment(\.locale, AppLanguage.shared.locale)
        }
    }
}
