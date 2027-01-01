import StoreKit
import StoreKitTest
import XCTest

@testable import StoreTestHost

/// Buys Pro in Apple's local test store. No account and no money. The price in the test file is made up.
///
/// Runs on the Mac, because the iOS 26.5 and 27.3 simulators don't connect to the test store from the command line.
@MainActor
final class ProStoreTests: XCTestCase {
    private var session: SKTestSession!
    private let store = ProStore.shared
    private var listener: Task<Void, Never>?

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "NapZero")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        store.isTrying = false
        // The store lags a little behind, so an older test's purchase can still show.
        for _ in 0..<50 {
            await store.checkOwned()
            if !store.isOwned { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(store.isUnlocked)
        await store.load()
        // The one from launch started before the test store did, so it hears nothing from it.
        listener = Task { await store.follow() }
        try await Task.sleep(for: .milliseconds(500))
    }

    override func tearDown() async throws {
        listener?.cancel()
        session.clearTransactions()
    }

    private func buy() async { await store.buy { try await $0.purchase() } }

    private func waitUntil(owned: Bool) async throws {
        for _ in 0..<50 where store.isOwned != owned {
            // What the app does each time it is opened.
            await store.refresh()
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(store.isOwned, owned)
    }

    func testFindsTheProduct() {
        XCTAssertEqual(store.status, .ready)
        XCTAssertEqual(store.product?.type, .nonConsumable)
        XCTAssertEqual(store.product?.isFamilyShareable, true)
    }

    func testBuyingUnlocksProAtOnce() async {
        await buy()
        XCTAssertTrue(store.isOwned)
        XCTAssertEqual(store.status, .ready)
    }

    func testProIsStillThereAfterARelaunch() async throws {
        await buy()
        // At launch, Apple's list is all there is to go by.
        try await Task.sleep(for: .seconds(2))
        await store.checkOwned()
        XCTAssertTrue(store.isOwned)
    }

    func testARefundLocksProAgain() async throws {
        await buy()
        try await Task.sleep(for: .seconds(1))
        try session.refundTransaction(identifier: try XCTUnwrap(session.allTransactions().first).identifier)
        try await waitUntil(owned: false)
    }

    func testAParentCanApproveLater() async throws {
        session.askToBuyEnabled = true
        await buy()
        XCTAssertEqual(store.status, .waiting)
        XCTAssertFalse(store.isOwned)
        try session.approveAskToBuyTransaction(identifier: try XCTUnwrap(session.allTransactions().first).identifier)
        try await waitUntil(owned: true)
    }

    func testAFailedPurchaseUnlocksNothing() async {
        session.failTransactionsEnabled = true
        await buy()
        XCTAssertFalse(store.isOwned)
        guard case .failed = store.status else { return XCTFail("\(store.status)") }
    }
}
