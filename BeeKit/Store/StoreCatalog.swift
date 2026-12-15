import Foundation

/// The App Store product IDs the app sells. Each option lives in its own file so the honey-pack and
/// subscription branches can each fill in their list without touching the other's.
///
/// Product IDs must match what is created in App Store Connect exactly. Apple never lets a deleted
/// product ID be reused, so create them only once the IDs here are settled.
public enum StoreCatalog { public static var allProductIDs: [String] { honeyPackIDs + subscriptionIDs } }
