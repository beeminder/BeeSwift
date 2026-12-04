import Foundation

public enum StoreError: LocalizedError, Equatable {
  /// Product IDs the app asked for that the App Store did not return (not created yet, or a typo).
  case missingProducts([String])
  /// StoreKit could not verify Apple's signature on a transaction.
  case unverified(String)
  /// The server endpoints in `UnbuiltStoreBackend` do not exist yet.
  case backendNotBuilt

  public var errorDescription: String? {
    switch self {
    // TODO: Error copy. Conveys: some products are missing from the App Store; lists their IDs.
    case .missingProducts(let ids): return "Merces in taberna desunt: \(ids.joined(separator: ", "))"
    // TODO: Error copy. Conveys: Apple's signature on this purchase didn't check out, so nothing was credited.
    case .unverified(let reason): return "Emptio probari non potuit: \(reason)"
    // TODO: Error copy. Conveys: purchases aren't connected to Beeminder accounts yet.
    case .backendNotBuilt: return "Emptiones nondum cum rationibus Beeminder coniunctae sunt."
    }
  }
}
