// StoreKit 2 one-time purchase (non-consumable, one product per platform, Rp 79.000): loads the
// product, buys it, restores it (AppStore.sync), reads the verified current entitlements at launch and
// listens to Transaction.updates. A refunded or revoked purchase turns paid off again. It publishes
// isPaid, which removes the weekly limit (macOS) or the ads (iOS / iPadOS).
import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class EntitlementService: PurchaseProviding {
    let productID: String
    private(set) var isPaid = false
    private(set) var product: Product?
    private(set) var purchaseDate: Date?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init(productID: String = AppConfig.productID) {
        self.productID = productID
    }

    var canPurchase: Bool { product != nil && !isPaid }
    var displayPrice: String? { product?.displayPrice }

    /// At launch: listen for transactions made elsewhere (Ask to Buy, other devices, refunds), then load.
    func start() async {
        if updatesTask == nil {
            updatesTask = Task { [weak self] in
                for await update in Transaction.updates {
                    if case .verified(let t) = update { await t.finish() }
                    await self?.refresh()
                }
            }
        }
        await loadProduct()
        await refresh()
    }

    func loadProduct() async {
        do {
            product = try await Product.products(for: [productID]).first
        } catch {
            PrivacyLog.failure("store.products", code: (error as NSError).code)
        }
    }

    /// Paid when a verified, not revoked transaction for our product is among the current entitlements.
    func refresh() async {
        var paid = false
        var date: Date?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.productID == productID, t.revocationDate == nil else { continue }
            paid = true
            date = t.purchaseDate
        }
        isPaid = paid
        purchaseDate = date
    }

    func purchase() async -> PurchaseOutcome {
        if product == nil { await loadProduct() }
        guard let product else { return .failed }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let t) = verification else {
                    PrivacyLog.event("store.unverified")
                    return .failed
                }
                await t.finish()
                await refresh()
                PrivacyLog.event("store.purchased")
                return isPaid ? .purchased : .failed
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch {
            PrivacyLog.failure("store.purchase", code: (error as NSError).code)
            return .failed
        }
    }

    func restore() async -> Bool {
        do { try await AppStore.sync() } catch {
            PrivacyLog.failure("store.sync", code: (error as NSError).code)
        }
        await refresh()
        return isPaid
    }
}
