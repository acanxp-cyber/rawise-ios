import Foundation
import Observation
import StoreKit

/**
 One non-consumable, bought once. Everything the app knows is computed on the device and stored on it,
 so there is nothing recurring to pay for; a subscription would be charging for a server that does not exist.
 */
@MainActor
@Observable
final class PurchaseManager {
    var product: Product?
    var isPro = false
    var busy = false
    var message: String?

    private var updates: Task<Void, Never>?

    init() {
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = update {
                    await transaction.finish()
                    await self.refresh()
                }
            }
        }
    }


    var priceLabel: String {
        product?.displayPrice ?? AppConfig.proPriceLabel
    }

    func load() async {
        do {
            product = try await Product.products(for: [AppConfig.proProductId]).first
        } catch {
            message = error.localizedDescription
        }
        await refresh()
    }

    func refresh() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == AppConfig.proProductId,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        isPro = owned
    }

    /// Returns true when the purchase went through.
    @discardableResult
    func purchase() async -> Bool {
        guard let product else {
            message = L.s("paywall.unavailable")
            return false
        }
        busy = true
        defer { busy = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refresh()
                    return isPro
                }
                message = L.s("paywall.failed")
                return false
            case .userCancelled:
                return false
            case .pending:
                message = L.s("paywall.pending")
                return false
            @unknown default:
                return false
            }
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        do {
            try await StoreKit.AppStore.sync()
            await refresh()
            if !isPro { message = L.s("paywall.nothingToRestore") }
        } catch {
            message = error.localizedDescription
        }
    }
}
