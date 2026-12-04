import Foundation

extension StoreCatalog {
  /// Consumable products that add Honey Money to the user's account.
  ///
  /// TODO(decide before creating in App Store Connect): the IDs, how many packs, their prices, and how much Honey
  /// Money each one credits. The server decides the credit from the product ID, so the app never states an amount.
  public static let honeyPackIDs: [String] = [
    "com.beeminder.beeminder.honey10", "com.beeminder.beeminder.honey25", "com.beeminder.beeminder.honey50",
  ]
}
