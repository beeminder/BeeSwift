import Foundation
import SwiftyJSON

/// The Beeminder server's side of an App Store purchase. Two jobs:
///
/// 1. `appAccountToken()`: a UUID that names the Beeminder user. StoreKit stamps it on every transaction and on
///    every App Store Server Notification, which is how the server knows whose account to credit, including for
///    renewals and refunds that arrive with no app running.
/// 2. `submit(signedTransaction:)`: hand the server the transaction exactly as Apple signed it (a JWS string). The
///    server verifies Apple's signature itself and credits the account. Only once this returns does the app tell
///    StoreKit the transaction is finished; until then StoreKit keeps redelivering it, so a dropped request is
///    retried instead of losing the user's money.
public protocol StoreBackend {
  func appAccountToken() async throws -> UUID
  func submit(signedTransaction jws: String) async throws
}

/// The server's App Store endpoints, called as the signed-in user.
public struct BeeminderStoreBackend: StoreBackend {
  static let accountURL = "api/private/appstore/account.json"
  static let transactionsURL = "api/private/appstore/transactions.json"

  private let requestManager: RequestManager

  public init(requestManager: RequestManager) { self.requestManager = requestManager }

  public func appAccountToken() async throws -> UUID {
    let response = try await requestManager.get(url: Self.accountURL)
    guard let response, let string = JSON(response)["app_account_token"].string, let token = UUID(uuidString: string)
    else { throw StoreError.invalidAccountToken }
    return token
  }

  /// Returns once the server has dealt with the transaction for good: credited it, recognised it as already
  /// credited, or recognised it as refunded. The server answers all three with a 2xx. Anything else makes
  /// RequestManager throw, which leaves the transaction unfinished.
  public func submit(signedTransaction jws: String) async throws {
    let _ = try await requestManager.post(url: Self.transactionsURL, parameters: ["signed_transaction": jws])
  }
}
