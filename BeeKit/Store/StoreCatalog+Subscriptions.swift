import Foundation

extension StoreCatalog {
  /// Auto-renewable subscriptions for the premium plans, all in one App Store subscription group so Apple handles
  /// upgrades, downgrades, and proration between them.
  ///
  /// TODO(decide before creating in App Store Connect): the IDs, which plans and billing periods to offer (the web
  /// allows any number of months; Apple allows 1 week, 1, 2, 3, or 6 months, or 1 year), and the prices. Apple ranks
  /// plans within the group in App Store Connect, which must match the web order: Infinibee < Bee Plus < Beemium.
  public static let subscriptionIDs: [String] = [
    "com.beeminder.beeminder.infinibee.monthly", "com.beeminder.beeminder.infinibee.yearly",
    "com.beeminder.beeminder.beeplus.monthly", "com.beeminder.beeminder.beeplus.yearly",
    "com.beeminder.beeminder.beemium.monthly", "com.beeminder.beeminder.beemium.yearly",
  ]
}
