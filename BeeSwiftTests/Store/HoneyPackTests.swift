import StoreKit
import StoreKitTest
import XCTest

@testable import BeeKit

/// Quals for the honey-pack catalog, against a local StoreKit configuration mirroring what App Store Connect should
/// have. If App Store Connect and HoneyPacks.storekit disagree, fix HoneyPacks.storekit to match.
final class HoneyPackTests: XCTestCase {
  var session: SKTestSession!

  override func setUpWithError() throws { session = try makeTestSession("HoneyPacks.storekit") }

  func testHoneyPackIDsAreDistinctAndNamespacedToTheApp() {
    XCTAssertFalse(StoreCatalog.honeyPackIDs.isEmpty)
    XCTAssertEqual(Set(StoreCatalog.honeyPackIDs).count, StoreCatalog.honeyPackIDs.count)
    for id in StoreCatalog.honeyPackIDs { XCTAssertTrue(id.hasPrefix("com.beeminder.beeminder."), id) }
  }

  // Replicata: load the honey-pack catalog. Expectata: every pack loads, in catalog order, as a consumable.
  func testEveryHoneyPackLoadsAsConsumable() async throws {
    let manager = StoreManager(backend: FakeStoreBackend(), productIDs: StoreCatalog.honeyPackIDs)
    let products = try await manager.products()
    XCTAssertEqual(products.map(\.id), StoreCatalog.honeyPackIDs)
    for product in products { XCTAssertEqual(product.type, .consumable, product.id) }
  }

  // Replicata: buy each honey pack twice. Expectata: every purchase goes to the server and is finished, since a
  // consumable can be bought again and again.
  func testEachHoneyPackCanBeBoughtRepeatedly() async throws {
    let backend = FakeStoreBackend()
    let manager = StoreManager(backend: backend, productIDs: StoreCatalog.honeyPackIDs)
    let products = try await manager.products()
    for product in products + products {
      let outcome = try await manager.purchase(product)
      XCTAssertEqual(outcome, .purchased(amountText: "H$10"))
    }
    let submittedIDs = try backend.submittedJWS.map { try jwsPayload($0)["productId"] as? String }
    XCTAssertEqual(submittedIDs, StoreCatalog.honeyPackIDs + StoreCatalog.honeyPackIDs)
  }
}
