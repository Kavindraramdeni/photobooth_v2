import Foundation
import StoreKit

/// StoreKit 2 subscription & Event Pass manager.
@MainActor
final class SubscriptionManager: ObservableObject {
    static let shared = SubscriptionManager()

    @Published private(set) var products: [Product] = []
    @Published private(set) var activeTier: SubscriptionTier = .free
    @Published private(set) var isPurchasing = false
    @Published var lastError: String?

    private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = listenForTransactionUpdates()
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    var isProUnlocked: Bool {
        activeTier != .free
    }

    func loadProducts() async {
        let ids = SubscriptionTier.allCases
            .filter { $0 != .free }
            .map(\.productID)
        do {
            products = try await Product.products(for: ids)
        } catch {
            LogStore.shared.log("StoreKit loadProducts skipped/offline: \(error.localizedDescription)")
        }
    }

    func product(for tier: SubscriptionTier) -> Product? {
        products.first { $0.id == tier.productID }
    }

    func purchase(_ tier: SubscriptionTier) async {
        guard let product = product(for: tier) else {
            lastError = "App Store product not yet configured in App Store Connect."
            return
        }

        isPurchasing = true
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await transaction.finish()
                await refreshEntitlements()
                SBTheme.hapticSuccess()
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            lastError = error.localizedDescription
            SBTheme.hapticError()
        }
    }

    func restorePurchases() async {
        try? await AppStore.sync()
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        var resolved: SubscriptionTier = .free
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if let tier = SubscriptionTier.allCases.first(where: { $0.productID == transaction.productID }) {
                resolved = tier
            }
        }
        activeTier = resolved
    }

    private func listenForTransactionUpdates() -> Task<Void, Never> {
        Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard let self else { continue }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe): return safe
        case .unverified(_, let error): throw error
        }
    }
}
