import XCTest

@testable import BeeKit

/// Answers GET and POST from canned values and records what was asked.
private class RecordingRequestManager: RequestManager {
  var getResponse: Any?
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
    return ["status": "credited"]
  }
}

final class StoreBackendTests: XCTestCase {
  private var requestManager: RecordingRequestManager!
  private var backend: BeeminderStoreBackend!

  override func setUp() {
    requestManager = RecordingRequestManager()
    backend = BeeminderStoreBackend(requestManager: requestManager)
  }

  // Replicata: the server names the user's app account token. Expectata: that UUID, from the account endpoint.
  func testAppAccountTokenComesFromTheAccountEndpoint() async throws {
    requestManager.getResponse = ["app_account_token": "0f8fad5b-d9cb-469f-a165-70867728950e", "honey_balance": 12.5]

    let token = try await backend.appAccountToken()

    XCTAssertEqual(token, UUID(uuidString: "0F8FAD5B-D9CB-469F-A165-70867728950E"))
    XCTAssertEqual(requestManager.gets, ["api/private/appstore/account.json"])
  }

  // Replicata: the server's answer has no token, a token that is not a UUID, or no JSON at all. Expectata: each
  // throws, so no purchase starts without a known account.
  func testAppAccountTokenThrowsWithoutAUsableToken() async throws {
    let unusable: [Any?] = [["honey_balance": 3], ["app_account_token": "not-a-uuid"], ["app_account_token": 7], nil]
    for response in unusable {
      requestManager.getResponse = response
      do {
        _ = try await backend.appAccountToken()
        XCTFail("appAccountToken should throw for \(String(describing: response))")
      } catch let error as StoreError { XCTAssertEqual(error, .invalidAccountToken) }
    }
  }

  // Replicata: submit a signed transaction. Expectata: one POST to the transactions endpoint carrying the JWS
  // untouched.
  func testSubmitPostsTheSignedTransaction() async throws {
    try await backend.submit(signedTransaction: "header.payload.signature")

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
      try await backend.submit(signedTransaction: "header.payload.signature")
      XCTFail("submit should throw when the request fails")
    } catch ServerError.serverError(let code) { XCTAssertEqual(code, 503) }
  }
}
