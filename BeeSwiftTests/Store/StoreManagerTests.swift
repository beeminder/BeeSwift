import StoreKit
import StoreKitTest
import XCTest

@testable import BeeKit

/// Records what StoreManager hands the server, and can be told to fail.
final class FakeStoreBackend: StoreBackend {
  let token = UUID()
  var submittedJWS: [String] = []
  var balanceText = "H$0"
  var failAccount = false
  var failSubmit = false
  var settlement = StoreSettlement.credited(amountText: "H$10")

  struct SubmitFailed: Error {}

  func account() async throws -> StoreAccount {
    if failAccount { throw StoreError.invalidAccount }
    return StoreAccount(appAccountToken: token, honeyBalanceText: balanceText)
  }
  func submit(signedTransaction jws: String) async throws -> StoreSettlement {
    if failSubmit { throw SubmitFailed() }
    submittedJWS.append(jws)
    return settlement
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

    XCTAssertEqual(outcome, .purchased(amountText: "H$10"))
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
    } catch let error as StoreError { XCTAssertEqual(error, .notCredited) }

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

  // Replicata: ask for the balance. Expectata: the server's text, untouched.
  func testHoneyBalanceTextIsTheServersText() async throws {
    let backend = FakeStoreBackend()
    backend.balanceText = "H$12.50"
    let manager = StoreManager(backend: backend, productIDs: [consumableID])

    let text = try await manager.honeyBalanceText()

    XCTAssertEqual(text, "H$12.50")
  }

  // Replicata: buy while the server cannot say whose account it is. Expectata: the purchase throws before Apple
  // charges anything.
  func testFailedAccountRefusesBeforeCharging() async throws {
    let backend = FakeStoreBackend()
    backend.failAccount = true
    let manager = StoreManager(backend: backend, productIDs: [consumableID])
    let product = try await manager.products()[0]
    do {
      _ = try await manager.purchase(product)
      XCTFail("purchase should throw when the account cannot be fetched")
    } catch let error as StoreError { XCTAssertEqual(error, .invalidAccount) }
    XCTAssertEqual(session.allTransactions().count, 0)
  }

  // Replicata: a purchase the server rejected, then the server recovers and the store screen sweeps unfinished
  // transactions. Expectata: the sweep submits that transaction once and finishes it.
  func testDeliverUnfinishedSubmitsAndFinishesAnEarlierFailure() async throws {
    let backend = FakeStoreBackend()
    backend.failSubmit = true
    let manager = StoreManager(backend: backend, productIDs: [consumableID])
    let product = try await manager.products()[0]
    do {
      _ = try await manager.purchase(product)
      XCTFail("purchase should throw when the server rejects the transaction")
    } catch let error as StoreError { XCTAssertEqual(error, .notCredited) }

    backend.failSubmit = false
    let delivered = try await manager.deliverUnfinished()

    XCTAssertEqual(delivered, [.credited(amountText: "H$10")])
    XCTAssertEqual(backend.submittedJWS.count, 1)
    XCTAssertEqual(try jwsPayload(backend.submittedJWS[0])["productId"] as? String, consumableID)
    let unfinished = await unfinishedProductIDs()
    XCTAssertEqual(unfinished, [])
  }

  // Replicata: sweep unfinished transactions while the server still rejects them. Expectata: the sweep throws and
  // the transaction stays unfinished for the next try.
  func testDeliverUnfinishedThrowsAndKeepsWhatTheServerStillRejects() async throws {
    let backend = FakeStoreBackend()
    backend.failSubmit = true
    let manager = StoreManager(backend: backend, productIDs: [consumableID])
    let product = try await manager.products()[0]
    do {
      _ = try await manager.purchase(product)
      XCTFail("purchase should throw when the server rejects the transaction")
    } catch let error as StoreError { XCTAssertEqual(error, .notCredited) }

    do {
      _ = try await manager.deliverUnfinished()
      XCTFail("deliverUnfinished should throw while the server rejects the transaction")
    } catch let error as StoreError { XCTAssertEqual(error, .notCredited) }

    let unfinished = await unfinishedProductIDs()
    XCTAssertEqual(unfinished, [consumableID])
  }

  // Replicata: a purchase the server rejected is refunded by Apple before the next sweep, so the server now answers
  // "revoked". Expectata: the sweep reports it as revoked, not credited, and finishes it so it is not sent again.
  func testDeliverUnfinishedFinishesWhatTheServerCallsRevoked() async throws {
    let backend = FakeStoreBackend()
    backend.failSubmit = true
    let manager = StoreManager(backend: backend, productIDs: [consumableID])
    let product = try await manager.products()[0]
    do {
      _ = try await manager.purchase(product)
      XCTFail("purchase should throw when the server rejects the transaction")
    } catch let error as StoreError { XCTAssertEqual(error, .notCredited) }

    backend.failSubmit = false
    backend.settlement = .revoked
    let delivered = try await manager.deliverUnfinished()

    XCTAssertEqual(delivered, [.revoked])
    let unfinished = await unfinishedProductIDs()
    XCTAssertEqual(unfinished, [])
  }

  // Replicata: sweep with nothing unfinished. Expectata: nothing is sent to the server.
  func testDeliverUnfinishedWithNothingPendingSubmitsNothing() async throws {
    let backend = FakeStoreBackend()
    let manager = StoreManager(backend: backend, productIDs: [consumableID])

    let delivered = try await manager.deliverUnfinished()

    XCTAssertEqual(delivered, [])
    XCTAssertEqual(backend.submittedJWS, [])
  }

  private func unfinishedProductIDs() async -> [String] {
    var ids: [String] = []
    for await verification in Transaction.unfinished { ids.append(verification.unsafePayloadValue.productID) }
    return ids
  }
}
