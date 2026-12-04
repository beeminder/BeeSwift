import Foundation

/// The Beeminder server's side of an App Store purchase. Two jobs:
///
/// 1. `appAccountToken()`: a UUID that names the Beeminder user. StoreKit stamps it on every transaction and on
///    every App Store Server Notification, which is how the server knows whose account to credit, including for
///    renewals and refunds that arrive with no app running.
/// 2. `submit(signedTransaction:)`: hand the server the transaction exactly as Apple signed it (a JWS string). The
///    server verifies Apple's signature itself and credits the account. Only once this returns does the app tell
///    StoreKit the transaction is finished; until then StoreKit keeps redelivering it, so a dropped request is
///    retried on the next launch instead of losing the user's money.
public protocol StoreBackend {
  func appAccountToken() async throws -> UUID
  func submit(signedTransaction jws: String) async throws
}

/// Placeholder until the server endpoints exist. Every call fails loudly, so no purchase can start against it.
///
/// TODO(server side): replace with a RequestManager-backed implementation once these exist:
/// - an endpoint returning the signed-in user's app account token (a UUID the server stores per user)
/// - an endpoint accepting a signed transaction (JWS), verifying it with Apple, and crediting the user
/// - an App Store Server Notifications V2 endpoint for renewals, refunds, and revocations
/// The paths and payloads are deliberately not invented here.
public struct UnbuiltStoreBackend: StoreBackend {
  public init() {}
  public func appAccountToken() async throws -> UUID { throw StoreError.backendNotBuilt }
  public func submit(signedTransaction jws: String) async throws { throw StoreError.backendNotBuilt }
}
