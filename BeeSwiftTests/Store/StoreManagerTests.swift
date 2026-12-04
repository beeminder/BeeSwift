import StoreKit
import StoreKitTest
import XCTest

@testable import BeeKit

/// Records what StoreManager hands the server, and can be told to fail.
final class FakeStoreBackend: StoreBackend {
  let token = UUID()
  var submittedJWS: [String] = []
  var failSubmit = false

  struct SubmitFailed: Error {}

  func appAccountToken() async throws -> UUID { token }
  func submit(signedTransaction jws: String) async throws {
    if failSubmit { throw SubmitFailed() }
    submittedJWS.append(jws)
  }
}

/// Decodes the payload (middle part) of a JWS without checking the signature.
func jwsPayload(_ jws: String) throws -> [String: Any] {
  let parts = jws.split(separator: ".")
  XCTAssertEqual(parts.count, 3)
  var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
  base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
  let data = try XCTUnwrap(Data(base64Encoded: base64))
  return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
}

/// Loads a StoreKit configuration file that sits next to the test source, so tests buy against a local fake App Store.
func makeTestSession(_ fileName: String) throws -> SKTestSession {
  let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(fileName)
  let session = try SKTestSession(contentsOf: url)
  session.resetToDefaultState()
  session.disableDialogs = true
  session.clearTransactions()
  return session
}

final class StoreManagerTests: XCTestCase {
  let consumableID = "test.consumable"
  var session: SKTestSession!

  override func setUpWithError() throws { session = try makeTestSession("StoreKitTest.storekit") }

  // Replicata: buy a product. Expectata: the server gets one signed transaction for that product, stamped with the
  // user's app account token, and the transaction is finished.
  func testPurchaseSubmitsSignedTransactionStampedWithAccountTokenThenFinishes() async throws {
    let backend = FakeStoreBackend()
    let manager = StoreManager(backend: backend, productIDs: [consumableID])
    let product = try await manager.products()[0]

    let outcome = try await manager.purchase(product)

    XCTAssertEqual(outcome, .purchased)
    XCTAssertEqual(backend.submittedJWS.count, 1)
    let payload = try jwsPayload(backend.submittedJWS[0])
    XCTAssertEqual(payload["productId"] as? String, consumableID)
    XCTAssertEqual((payload["appAccountToken"] as? String)?.lowercased(), backend.token.uuidString.lowercased())
    let unfinished = await unfinishedProductIDs()
    XCTAssertEqual(unfinished, [])
  }

  // Replicata: buy a product while the server rejects the transaction. Expectata: the purchase throws and the
  // transaction stays unfinished, so StoreKit redelivers it later instead of the user losing their money.
  func testFailedSubmitLeavesTransactionUnfinished() async throws {
    let backend = FakeStoreBackend()
    backend.failSubmit = true
    let manager = StoreManager(backend: backend, productIDs: [consumableID])
    let product = try await manager.products()[0]

    do {
      _ = try await manager.purchase(product)
      XCTFail("purchase should throw when the server rejects the transaction")
    } catch is FakeStoreBackend.SubmitFailed {}

    let unfinished = await unfinishedProductIDs()
    XCTAssertEqual(unfinished, [consumableID])
  }

  // Replicata: ask for a product ID the App Store doesn't have. Expectata: products() throws, naming the missing ID.
  func testMissingProductsThrowsNamingThem() async throws {
    let manager = StoreManager(backend: FakeStoreBackend(), productIDs: [consumableID, "test.nonexistent"])
    do {
      _ = try await manager.products()
      XCTFail("products() should throw when a product is missing")
    } catch let error as StoreError { XCTAssertEqual(error, .missingProducts(["test.nonexistent"])) }
  }

  // Replicata: buy with the placeholder backend. Expectata: it refuses before Apple charges anything.
  func testUnbuiltBackendRefusesBeforeCharging() async throws {
    let manager = StoreManager(backend: UnbuiltStoreBackend(), productIDs: [consumableID])
    let product = try await manager.products()[0]
    do {
      _ = try await manager.purchase(product)
      XCTFail("purchase should throw with the unbuilt backend")
    } catch let error as StoreError { XCTAssertEqual(error, .backendNotBuilt) }
    XCTAssertEqual(session.allTransactions().count, 0)
  }

  private func unfinishedProductIDs() async -> [String] {
    var ids: [String] = []
    for await verification in Transaction.unfinished { ids.append(verification.unsafePayloadValue.productID) }
    return ids
  }
}
