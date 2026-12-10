import Foundation

extension StoreCatalog {
  /// Consumable products that add Honey Money to the user's account. The server decides the credit from the product
  /// ID, so the app never states an amount.
  ///
  /// One pack exists in App Store Connect so far. Every ID listed here must exist there: the store screen refuses to
  /// load if Apple is missing any of them.
  public static let honeyPackIDs: [String] = ["com.beeminder.beeminder.honey10"]
}
