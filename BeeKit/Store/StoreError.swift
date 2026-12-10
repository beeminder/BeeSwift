import Foundation

public enum StoreError: LocalizedError, Equatable {
  /// Product IDs the app asked for that the App Store did not return (not created yet, or a typo).
  case missingProducts([String])
  /// StoreKit could not verify Apple's signature on a transaction.
  case unverified(String)
  /// The server's answer to "who is this user, to the App Store" held no usable UUID. Thrown before Apple is asked
  /// to charge anything.
  case invalidAccountToken

  public var errorDescription: String? {
    switch self {
    // TODO: Error copy. Conveys: some products are missing from the App Store; lists their IDs.
    case .missingProducts(let ids): return "Merces in taberna desunt: \(ids.joined(separator: ", "))"
    // TODO: Error copy. Conveys: Apple's signature on this purchase didn't check out, so nothing was credited.
    case .unverified(let reason): return "Emptio probari non potuit: \(reason)"
    // TODO:RUS Error copy. Conveys: Beeminder's server didn't say which account the purchase is for, so the purchase
    // was not started and nothing was charged.
    case .invalidAccountToken:
      return "Сервер Beeminder не сообщил, на какой аккаунт оформить покупку. Деньги не списаны."
    }
  }
}
