import Observation
import StoreKit

/// NapZero Pro: one purchase, kept by Apple. Nothing here can affect an alarm.
@MainActor @Observable
final class ProStore {
    static let shared = ProStore()
    static let productID = "com.napzero.pro"

    enum Status: Equatable {
        case loading
        /// Apple has no such product, or can't be reached.
        case notOnSale
        case ready
        case buying
        /// Waiting for someone else, such as a parent.
        case waiting
        case failed(String)
    }

    private(set) var product: Product?
    private(set) var status = Status.loading
    private(set) var isOwned = false {
        didSet { if isOwned != oldValue { onChange?() } }
    }
    /// Called when Pro is switched on or off.
    @ObservationIgnored var onChange: (() -> Void)?

    #if TEST_VERSION
        /// Lets testers use Pro before it can be bought. Not part of the App Store version.
        var isTrying = UserDefaults.standard.bool(forKey: "tryPro") {
            didSet {
                UserDefaults.standard.set(isTrying, forKey: "tryPro")
                onChange?()
            }
        }
    #else
        let isTrying = false
    #endif

    var isUnlocked: Bool { isOwned || isTrying }

    /// Follows purchases and refunds for as long as the app runs, including ones made on another device.
    func follow() async {
        // Listens at once, so nothing is missed while the first check runs.
        async let firstCheck: Void = checkOwned()
        for await update in Transaction.updates {
            if case .verified(let transaction) = update { await apply(transaction) }
        }
        await firstCheck
    }

    func load() async {
        if product == nil { status = .loading }
        product = try? await Product.products(for: [Self.productID]).first
        status = product == nil ? .notOnSale : .ready
    }

    func buy(with purchase: (Product) async throws -> Product.PurchaseResult) async {
        guard let product else { return }
        status = .buying
        do {
            switch try await purchase(product) {
            case .success(.verified(let transaction)):
                await apply(transaction)
                status = .ready
            case .success(.unverified):
                status = .failed("Apple couldn't confirm this purchase. Try Restore purchase.")
            case .pending: status = .waiting
            case .userCancelled: status = .ready
            @unknown default: status = .ready
            }
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    func restore() async {
        do {
            try await AppStore.sync()
            await checkOwned()
            status = isOwned ? .ready : .failed("No purchase found for this Apple Account.")
        } catch StoreKitError.userCancelled {
            return
        } catch {
            status = .failed(error.localizedDescription)
        }
    }

    /// Apple's list of owned products is updated a moment after a purchase or refund,
    /// so this goes by the transaction itself.
    private func apply(_ transaction: Transaction) async {
        if transaction.productID == Self.productID { isOwned = transaction.revocationDate == nil }
        await transaction.finish()
    }

    func checkOwned() async { isOwned = await isListed() }

    /// For each time the app opens. Asking is also what makes Apple send refunds and approvals to `follow`.
    /// It never locks Pro itself, because the list can be a moment behind a new purchase.
    func refresh() async {
        if await isListed() { isOwned = true }
    }

    private func isListed() async -> Bool {
        var found = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.productID == Self.productID,
                transaction.revocationDate == nil
            {
                found = true
            }
        }
        return found
    }
}
