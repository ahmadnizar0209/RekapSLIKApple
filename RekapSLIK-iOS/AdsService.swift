// AdMob for the free iOS / iPadOS version: every request is non-personalised (npa=1), the app never
// shows the tracking prompt and never reads the IDFA, the SDK is pinned (12.14.0), and the banner sits
// in its own slot at the bottom of the window, never over debtor data. Paid = no ads and no SDK start.
// Debug builds and the simulator request Google's test banner unit (AppConfig.bannerUnitID).
import SwiftUI
import Observation
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif

@MainActor
@Observable
final class AdsService {
    @ObservationIgnored private let purchase: any PurchaseProviding
    private(set) var started = false

    init(purchase: any PurchaseProviding) { self.purchase = purchase }

    /// The banner slot is shown only to free users.
    var showsBanner: Bool { !purchase.isPaid }

    /// Starts the SDK once, for free users only (no consent or tracking prompt: ads are non-personalised).
    func startIfNeeded() {
        guard !started, showsBanner else { return }
        started = true
        #if canImport(GoogleMobileAds)
        MobileAds.shared.start(completionHandler: nil)
        #endif
        PrivacyLog.event("ads.start")
    }

    #if canImport(GoogleMobileAds)
    /// A non-personalised request carrying no app data (never any iDeb value).
    func makeRequest() -> Request {
        let request = Request()
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        request.register(extras)
        return request
    }
    #endif
}

/// Bottom banner slot: an anchored adaptive banner labelled "Iklan"; collapses with no fill or when paid.
struct AdBannerSlot: View {
    @Environment(AdsService.self) private var ads
    @State private var loaded = false
    @State private var height: CGFloat = 0

    var body: some View {
        #if canImport(GoogleMobileAds)
        if ads.showsBanner && ads.started {
            GeometryReader { geo in
                BannerHost(width: geo.size.width, ads: ads, loaded: $loaded, height: $height)
                    .frame(width: geo.size.width, height: height)
                    .overlay(alignment: .topLeading) {
                        if loaded {
                            Text(Messages.t("X-112")).font(.caption2.weight(.semibold))
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 3))
                                .padding(4)
                        }
                    }
            }
            .frame(height: loaded ? height : 0)
            .background(Theme.surface)
            .accessibilityLabel(Messages.t("X-112"))
        }
        #else
        EmptyView()
        #endif
    }
}

#if canImport(GoogleMobileAds)
private struct BannerHost: UIViewRepresentable {
    let width: CGFloat
    let ads: AdsService
    @Binding var loaded: Bool
    @Binding var height: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> BannerView {
        let size = currentOrientationAnchoredAdaptiveBanner(width: max(width, 320))
        let banner = BannerView(adSize: size)
        banner.adUnitID = AppConfig.bannerUnitID
        banner.delegate = context.coordinator
        banner.rootViewController = IOSPlatform.topViewController()
        context.coordinator.lastWidth = width
        DispatchQueue.main.async { height = size.size.height }
        banner.load(ads.makeRequest())
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {
        guard abs(context.coordinator.lastWidth - width) > 1, width > 0 else { return }
        context.coordinator.lastWidth = width
        let size = currentOrientationAnchoredAdaptiveBanner(width: width)
        banner.adSize = size
        DispatchQueue.main.async { height = size.size.height }
        banner.load(ads.makeRequest())
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        var parent: BannerHost
        var lastWidth: CGFloat = 0
        var hasShownAd = false
        init(_ parent: BannerHost) { self.parent = parent }
        func bannerViewDidReceiveAd(_ bannerView: BannerView) { hasShownAd = true; parent.loaded = true }
        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            if !hasShownAd { parent.loaded = false }
        }
    }
}
#endif
