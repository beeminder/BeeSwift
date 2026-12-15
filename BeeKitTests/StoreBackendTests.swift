import XCTest

@testable import BeeKit

/// Answers GET and POST from canned values and records what was asked.
private class RecordingRequestManager: RequestManager {
  var getResponse: Any?
  var postResponse: Any? = ["status": "credited", "honey_display": "H$10"]
  var postError: Error?
  var gets: [String] = []
  var posts: [(url: String, parameters: [String: Any]?)] = []

  override func get(url: String, parameters: [String: Any]? = nil) async throws -> Any? {
    gets.append(url)
    return getResponse
  }
  override func post(url: String, parameters: [String: Any]? = nil) async throws -> Any? {
    posts.append((url: url, parameters: parameters))
    if let postError { throw postError }
    return postResponse
  }
}

final class StoreBackendTests: XCTestCase {
  private var requestManager: RecordingRequestManager!
  private var backend: BeeminderStoreBackend!

  override func setUp() {
    requestManager = RecordingRequestManager()
    backend = BeeminderStoreBackend(requestManager: requestManager)
  }

  private let tokenString = "0f8fad5b-d9cb-469f-a165-70867728950e"

  // Replicata: the server describes the user's account. Expectata: its token as a UUID and its balance text exactly
  // as the server wrote it, from the account endpoint.
  func testAccountComesFromTheAccountEndpoint() async throws {
    requestManager.getResponse = [
      "app_account_token": tokenString, "honey_balance": 12.5, "honey_balance_display": "H$12.50",
    ]

    let account = try await backend.account()

    XCTAssertEqual(account.appAccountToken, UUID(uuidString: "0F8FAD5B-D9CB-469F-A165-70867728950E"))
    XCTAssertEqual(account.honeyBalanceText, "H$12.50")
    XCTAssertEqual(requestManager.gets, ["api/private/appstore/account.json"])
  }

  // Replicata: the server's answer has no token, a token that is not a UUID, no balance text, balance text that is
  // not a string, or no JSON at all. Expectata: each throws, so no purchase starts on a half-known account.
  func testAccountThrowsWhenTheAnswerIsUnusable() async throws {
    let unusable: [Any?] = [
      ["honey_balance_display": "H$3"], ["app_account_token": "not-a-uuid", "honey_balance_display": "H$3"],
      ["app_account_token": 7, "honey_balance_display": "H$3"], ["app_account_token": tokenString],
      ["app_account_token": tokenString, "honey_balance_display": 3], nil,
    ]
    for response in unusable {
      requestManager.getResponse = response
      do {
        _ = try await backend.account()
        XCTFail("account should throw for \(String(describing: response))")
      } catch let error as StoreError { XCTAssertEqual(error, .invalidAccount) }
    }
  }

  // Replicata: submit a signed transaction. Expectata: one POST to the transactions endpoint carrying the JWS
  // untouched.
  func testSubmitPostsTheSignedTransaction() async throws {
    _ = try await backend.submit(signedTransaction: "header.payload.signature")

    XCTAssertEqual(requestManager.posts.count, 1)
    XCTAssertEqual(requestManager.posts[0].url, "api/private/appstore/transactions.json")
    let parameters = requestManager.posts[0].parameters as? [String: String]
    XCTAssertEqual(parameters, ["signed_transaction": "header.payload.signature"])
  }

  // Replicata: the server refuses the transaction. Expectata: submit throws what RequestManager threw, so the caller
  // leaves the transaction unfinished.
  func testSubmitThrowsWhenTheServerRefuses() async throws {
    requestManager.postError = ServerError.serverError(503)
    do {
      _ = try await backend.submit(signedTransaction: "header.payload.signature")
      XCTFail("submit should throw when the request fails")
    } catch ServerError.serverError(let code) { XCTAssertEqual(code, 503) }
  }

  // Replicata: the server credits the transaction, or says it already had. Expectata: both read as credited, with
  // the amount text exactly as the server wrote it.
  func testSubmitReadsCreditedAndAlreadyCreditedWithTheServersAmountText() async throws {
    for status in ["credited", "already_credited"] {
      requestManager.postResponse = ["status": status, "honey": 25, "honey_display": "H$25"]
      let settlement = try await backend.submit(signedTransaction: "header.payload.signature")
      XCTAssertEqual(settlement, .credited(amountText: "H$25"), status)
    }
  }

  // Replicata: the server says Apple revoked the purchase. Expectata: revoked, with no amount.
  func testSubmitReadsRevoked() async throws {
    requestManager.postResponse = ["status": "revoked"]
    let settlement = try await backend.submit(signedTransaction: "header.payload.signature")
    XCTAssertEqual(settlement, .revoked)
  }

  // Replicata: a 2xx answer with no status, a status this app has never heard of, a credit with no amount text, or
  // no JSON at all. Expectata: each throws, so the transaction stays unfinished rather than being called delivered.
  func testSubmitThrowsOnAnAnswerItCannotRead() async throws {
    let unreadable: [Any?] = [
      ["honey_display": "H$10"], ["status": "mystery", "honey_display": "H$10"], ["status": "credited"],
      ["status": "credited", "honey_display": 10], nil,
    ]
    for response in unreadable {
      requestManager.postResponse = response
      do {
        _ = try await backend.submit(signedTransaction: "header.payload.signature")
        XCTFail("submit should throw for \(String(describing: response))")
      } catch is BeeminderStoreBackend.UnreadableSettlement {}
    }
  }
}
