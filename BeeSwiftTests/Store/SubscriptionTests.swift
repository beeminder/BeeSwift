import StoreKit
import StoreKitTest
import XCTest

@testable import BeeKit

/// Quals for the subscription catalog, against a local StoreKit configuration mirroring what App Store Connect should
/// have. If App Store Connect and Subscriptions.storekit disagree, fix Subscriptions.storekit to match.
final class SubscriptionTests: XCTestCase {
  var session: SKTestSession!

  override func setUpWithError() throws { session = try makeTestSession("Subscriptions.storekit") }

  func testSubscriptionIDsAreDistinctAndNamespacedToTheApp() {
    XCTAssertFalse(StoreCatalog.subscriptionIDs.isEmpty)
    XCTAssertEqual(Set(StoreCatalog.subscriptionIDs).count, StoreCatalog.subscriptionIDs.count)
    for id in StoreCatalog.subscriptionIDs { XCTAssertTrue(id.hasPrefix("com.beeminder.beeminder."), id) }
  }

  // Replicata: load the subscription catalog. Expectata: every plan loads, in catalog order, as an auto-renewable
  // subscription, all in one group (so Apple treats switching plans as an upgrade or downgrade, not a second plan).
  func testEverySubscriptionLoadsAsAutoRenewableInOneGroup() async throws {
    let manager = StoreManager(backend: FakeStoreBackend(), productIDs: StoreCatalog.subscriptionIDs)
    let products = try await manager.products()
    XCTAssertEqual(products.map(\.id), StoreCatalog.subscriptionIDs)
    for product in products { XCTAssertEqual(product.type, .autoRenewable, product.id) }
    XCTAssertEqual(Set(products.compactMap { $0.subscription?.subscriptionGroupID }).count, 1)
  }

  // Replicata: subscribe. Expectata: the server gets the signed transaction and the plan is a current entitlement.
  func testSubscribingSubmitsTransactionAndGrantsEntitlement() async throws {
    let backend = FakeStoreBackend()
    let manager = StoreManager(backend: backend, productIDs: StoreCatalog.subscriptionIDs)
    let product = try await manager.products()[0]

    let outcome = try await manager.purchase(product)

    XCTAssertEqual(outcome, .purchased)
    XCTAssertEqual(try backend.submittedJWS.map { try jwsPayload($0)["productId"] as? String }, [product.id])
    let entitled = await currentEntitlementIDs()
    XCTAssertEqual(entitled, [product.id])
  }

  // Replicata: subscribe, then restore purchases with a fresh server connection (as after a reinstall). Expectata:
  // the restore hands the server the active subscription again.
  func testRestoreResubmitsActiveSubscription() async throws {
    let product = try await StoreManager(backend: FakeStoreBackend(), productIDs: StoreCatalog.subscriptionIDs)
      .products()[0]
    _ = try await StoreManager(backend: FakeStoreBackend(), productIDs: StoreCatalog.subscriptionIDs).purchase(product)

    let backend = FakeStoreBackend()
    try await StoreManager(backend: backend, productIDs: StoreCatalog.subscriptionIDs).restorePurchases()

    XCTAssertEqual(try backend.submittedJWS.map { try jwsPayload($0)["productId"] as? String }, [product.id])
  }

  private func currentEntitlementIDs() async -> [String] {
    var ids: [String] = []
    for await verification in Transaction.currentEntitlements { ids.append(verification.unsafePayloadValue.productID) }
    return ids
  }
}
