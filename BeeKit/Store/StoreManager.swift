import Foundation
import OSLog
import StoreKit

/// Loads App Store products, buys them, and hands each completed transaction to the Beeminder server.
///
/// A transaction is finished (told to StoreKit as delivered) only after `StoreBackend.submit` succeeds. Anything
/// unfinished is redelivered by StoreKit, which `listenForTransactions` picks up at launch.
public final class StoreManager {
  private let logger = Logger(subsystem: "com.beeminder.beeminder", category: "StoreManager")
  private let backend: StoreBackend
  private let productIDs: [String]

  public enum PurchaseOutcome: Equatable {
    case purchased
    case cancelled
    /// Waiting on something outside the app, e.g. Ask to Buy. StoreKit delivers it later via Transaction.updates.
    case pending
  }

  public init(backend: StoreBackend, productIDs: [String] = StoreCatalog.allProductIDs) {
    self.backend = backend
    self.productIDs = productIDs
  }

  /// The products in catalog order. Throws if the App Store is missing any of them.
  public func products() async throws -> [Product] {
    let fetched = try await Product.products(for: productIDs)
    let byID = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })
    let missing = productIDs.filter { byID[$0] == nil }
    guard missing.isEmpty else { throw StoreError.missingProducts(missing) }
    return productIDs.map { byID[$0]! }
  }

  public func purchase(_ product: Product) async throws -> PurchaseOutcome {
    let token = try await backend.appAccountToken()
    let result = try await product.purchase(options: [.appAccountToken(token)])
    switch result {
    case .success(let verification):
      try await deliver(verification)
      return .purchased
    case .userCancelled: return .cancelled
    case .pending: return .pending
    @unknown default: fatalError("Unknown StoreKit purchase result: \(result)")
    }
  }

  /// Sends a transaction to the server, then finishes it. Throws, leaving it unfinished, if either step fails.
  public func deliver(_ verification: VerificationResult<Transaction>) async throws {
    switch verification {
    case .unverified(_, let error): throw StoreError.unverified(error.localizedDescription)
    case .verified(let transaction):
      try await backend.submit(signedTransaction: verification.jwsRepresentation)
      await transaction.finish()
    }
  }

  /// Delivers every transaction StoreKit reports from outside a purchase call: transactions left unfinished by
  /// earlier runs (StoreKit replays those right after launch), renewals, Ask to Buy approvals, and purchases on other
  /// devices. Runs for the life of the app, so start it at launch.
  public func listenForTransactions() async {
    for await verification in Transaction.updates { await deliverLoggingFailure(verification) }
  }

  private func deliverLoggingFailure(_ verification: VerificationResult<Transaction>) async {
    do { try await deliver(verification) } catch {
      // Not fatal: the transaction stays unfinished and StoreKit hands it back on the next launch.
      logger.error("Failed to deliver transaction \(verification.unsafePayloadValue.id): \(error, privacy: .public)")
    }
  }
}
