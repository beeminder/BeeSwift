import Foundation
import SwiftyJSON

/// The Beeminder server's side of an App Store purchase. Two jobs:
///
/// 1. `account()`: what the server says about the signed-in user. Its `appAccountToken` is a UUID that names the
///    Beeminder user: StoreKit stamps it on every transaction and on every App Store Server Notification, which is
///    how the server knows whose account to credit, including for renewals and refunds that arrive with no app
///    running. It also carries the user's Honey Money balance for the store screen.
/// 2. `submit(signedTransaction:)`: hand the server the transaction exactly as Apple signed it (a JWS string). The
///    server verifies Apple's signature itself and credits the account. Only once this returns does the app tell
///    StoreKit the transaction is finished; until then StoreKit keeps redelivering it, so a dropped request is
///    retried instead of losing the user's money.
public protocol StoreBackend {
  func account() async throws -> StoreAccount
  func submit(signedTransaction jws: String) async throws -> StoreSettlement
}

/// What the server did with a transaction, once it has dealt with it for good.
public enum StoreSettlement: Equatable {
  /// The account holds the honey for this purchase, credited just now or on an earlier attempt. The text is the
  /// amount as the server writes it, e.g. "H$10". The app has no table of what a product is worth.
  case credited(amountText: String)
  /// Apple refunded or revoked the purchase, so nothing is credited.
  case revoked
}

/// What the server says about the signed-in user, as far as the store is concerned.
public struct StoreAccount: Equatable {
  /// Names the Beeminder user to the App Store. Passed to StoreKit when a purchase starts.
  public let appAccountToken: UUID
  /// The user's Honey Money balance, formatted by the server exactly as the website shows it. The app never formats
  /// the amount itself, so the two cannot disagree.
  public let honeyBalanceText: String

  public init(appAccountToken: UUID, honeyBalanceText: String) {
    self.appAccountToken = appAccountToken
    self.honeyBalanceText = honeyBalanceText
  }
}

/// The server's App Store endpoints, called as the signed-in user.
public struct BeeminderStoreBackend: StoreBackend {
  static let accountURL = "api/private/appstore/account.json"
  static let transactionsURL = "api/private/appstore/transactions.json"

  private let requestManager: RequestManager

  public init(requestManager: RequestManager) { self.requestManager = requestManager }

  public func account() async throws -> StoreAccount {
    guard let response = try await requestManager.get(url: Self.accountURL) else { throw StoreError.invalidAccount }
    let json = JSON(response)
    guard let tokenString = json["app_account_token"].string, let token = UUID(uuidString: tokenString),
      let balanceText = json["honey_balance_display"].string
    else { throw StoreError.invalidAccount }
    return StoreAccount(appAccountToken: token, honeyBalanceText: balanceText)
  }

  /// Returns once the server has dealt with the transaction for good: credited it, recognised it as already
  /// credited, or recognised it as refunded. The server answers all three with a 2xx. Anything else makes
  /// RequestManager throw, and a 2xx this cannot read throws too; either way the transaction stays unfinished.
  public func submit(signedTransaction jws: String) async throws -> StoreSettlement {
    let response = try await requestManager.post(url: Self.transactionsURL, parameters: ["signed_transaction": jws])
    guard let response else { throw UnreadableSettlement(answer: "nothing") }
    let json = JSON(response)
    switch json["status"].string {
    case "credited", "already_credited":
      guard let amountText = json["honey_display"].string else { throw UnreadableSettlement(answer: "\(response)") }
      return .credited(amountText: amountText)
    case "revoked": return .revoked
    default: throw UnreadableSettlement(answer: "\(response)")
    }
  }

  /// The server answered a submitted transaction with a 2xx that says neither credited nor revoked. Never shown to
  /// the user: StoreManager reports every failed submission the same way and logs this.
  struct UnreadableSettlement: Error { let answer: String }
}
