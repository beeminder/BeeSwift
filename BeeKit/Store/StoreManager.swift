import Foundation
import OSLog
import StoreKit

/// Loads App Store products, buys them, and hands each completed transaction to the Beeminder server.
///
/// A transaction is finished (told to StoreKit as delivered) only after `StoreBackend.submit` succeeds. Anything
/// unfinished is kept by StoreKit: `listenForTransactions` picks it up at launch and `deliverUnfinished` on demand.
public final class StoreManager {
  private let logger = Logger(subsystem: "com.beeminder.beeminder", category: "StoreManager")
  private let backend: StoreBackend
  private let productIDs: [String]
  private let deliveries = DeliveryGate()

  public enum PurchaseOutcome: Equatable {
    /// Bought, and the server holds the honey. The text is the amount credited, as the server writes it.
    case purchased(amountText: String)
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

  /// The user's Honey Money balance, as text the server has already formatted for display.
  public func honeyBalanceText() async throws -> String { try await backend.account().honeyBalanceText }

  public func purchase(_ product: Product) async throws -> PurchaseOutcome {
    let token = try await backend.account().appAccountToken
    let result = try await product.purchase(options: [.appAccountToken(token)])
    switch result {
    case .success(let verification):
      switch try await deliver(verification) {
      case .credited(let amountText): return .purchased(amountText: amountText)
      // Apple revokes only what it has refunded, which cannot be true of a purchase made a moment ago. If it ever
      // is, the truthful report is that nothing was bought.
      case .revoked: return .cancelled
      }
    case .userCancelled: return .cancelled
    case .pending: return .pending
    @unknown default: fatalError("Unknown StoreKit purchase result: \(result)")
    }
  }

  /// Sends a transaction to the server, then finishes it, and returns what the server did with it. Throws, leaving
  /// it unfinished, if either step fails.
  ///
  /// Deliveries run one at a time. The launch listener, a purchase, and `deliverUnfinished` can all hold the same
  /// transaction, and the server must never be sent one transaction twice at the same moment.
  @discardableResult
  public func deliver(_ verification: VerificationResult<Transaction>) async throws -> StoreSettlement {
    await deliveries.enter()
    do {
      let settlement = try await submitAndFinish(verification)
      await deliveries.leave()
      return settlement
    } catch {
      await deliveries.leave()
      throw error
    }
  }

  private func submitAndFinish(_ verification: VerificationResult<Transaction>) async throws -> StoreSettlement {
    switch verification {
    case .unverified(_, let error): throw StoreError.unverified(error.localizedDescription)
    case .verified(let transaction):
      let settlement: StoreSettlement
      do { settlement = try await backend.submit(signedTransaction: verification.jwsRepresentation) } catch {
        // Apple has the money and the server does not have the transaction. The user is told exactly that, whatever
        // went wrong; what went wrong goes in the log.
        logger.error("Server did not accept transaction \(transaction.id): \(error, privacy: .public)")
        throw StoreError.notCredited
      }
      await transaction.finish()
      return settlement
    }
  }

  /// Delivers every transaction StoreKit still holds as unfinished: purchases Apple has charged for that the server
  /// had not accepted when the app last tried. Returns what the server did with each one it accepted. Tries them
  /// all, then throws the first failure if there was one; the ones that failed stay unfinished.
  public func deliverUnfinished() async throws -> [StoreSettlement] {
    var delivered: [StoreSettlement] = []
    var firstFailure: Error?
    for await verification in Transaction.unfinished {
      do {
        delivered.append(try await deliver(verification))
      } catch {
        logger.error("Failed to deliver transaction \(verification.unsafePayloadValue.id): \(error, privacy: .public)")
        if firstFailure == nil { firstFailure = error }
      }
    }
    if let firstFailure { throw firstFailure }
    return delivered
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

/// Lets one caller through at a time, in arrival order.
actor DeliveryGate {
  private var occupied = false
  private var waiting: [CheckedContinuation<Void, Never>] = []

  func enter() async {
    if !occupied {
      occupied = true
      return
    }
    await withCheckedContinuation { waiting.append($0) }
  }

  func leave() { if waiting.isEmpty { occupied = false } else { waiting.removeFirst().resume() } }
}
