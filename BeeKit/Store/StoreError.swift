import Foundation

public enum StoreError: LocalizedError, Equatable {
  /// Product IDs the app asked for that the App Store did not return (not created yet, or a typo).
  case missingProducts([String])
  /// StoreKit could not verify Apple's signature on a transaction.
  case unverified(String)
  /// The server's answer to "who is this user, to the App Store" was unusable: no UUID token, or no balance. Thrown
  /// before Apple is asked to charge anything.
  case invalidAccount
  /// Apple has charged for a purchase and the server has not accepted the transaction, whatever the reason. The
  /// transaction stays unfinished, so it is retried at the next launch and whenever the store screen opens. If Apple
  /// refunds the purchase the server answers "revoked" and the retries stop.
  case notCredited

  public var errorDescription: String? {
    switch self {
    case .missingProducts(let ids): return "Couldn't find that product (\(ids.joined(separator: ", ")))"
    case .unverified(let reason): return "Error validating the transaction (\(reason))"
    case .invalidAccount: return "Couldn't find that account"
    case .notCredited:
      return
        "You have been charged but there was an error crediting your Beeminder account. We will continue to retry the credit unless you cancel the charge."
    }
  }
}
