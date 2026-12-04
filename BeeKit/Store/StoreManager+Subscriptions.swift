import Foundation
import StoreKit

extension StoreManager {
  /// Asks the App Store for this Apple ID's purchases, then hands every current entitlement to the server, so a user
  /// who subscribed on another device or reinstalled the app gets their plan back. App Review requires a way to do
  /// this for subscriptions.
  public func restorePurchases() async throws {
    try await AppStore.sync()
    for await verification in Transaction.currentEntitlements { try await deliver(verification) }
  }
}
