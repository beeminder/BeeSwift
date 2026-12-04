import BeeKit
import MBProgressHUD
import SnapKit
import StoreKit
import UIKit

/// Lists the App Store products in `StoreCatalog` and buys the one tapped. Names, descriptions, and prices come from
/// App Store Connect, so the only copy here is the title and status messages.
class StoreViewController: UIViewController {
  private let storeManager: StoreManager
  private let statusLabel = BSLabel()
  private let tableView = UITableView(frame: .zero, style: .insetGrouped)
  private let cellReuseIdentifier = "storeProductCell"
  private var products: [Product] = []

  private enum Section: Int, CaseIterable {
    case products
    case subscriptionLinks
  }

  /// Rows App Review requires next to auto-renewable subscriptions (guidelines 3.1.1 and 3.1.2).
  private enum SubscriptionLink: Int, CaseIterable {
    case restore
    case manage
    case terms
    case privacy
  }

  init(storeManager: StoreManager) {
    self.storeManager = storeManager
    super.init(nibName: nil, bundle: nil)
  }
  required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func viewDidLoad() {
    super.viewDidLoad()
    // TODO: Screen title. Conveys: the in-app store.
    self.title = "Taberna"
    self.view.backgroundColor = .systemBackground

    statusLabel.numberOfLines = 0
    statusLabel.textAlignment = .center
    self.view.addSubview(statusLabel)
    statusLabel.snp.makeConstraints { make in
      make.top.equalTo(self.view.safeAreaLayoutGuide.snp.top).offset(10)
      make.left.right.equalTo(self.view.safeAreaLayoutGuide).inset(20)
    }

    self.view.addSubview(tableView)
    tableView.snp.makeConstraints { make in
      make.top.equalTo(statusLabel.snp.bottom).offset(10)
      make.left.right.bottom.equalTo(self.view)
    }
    tableView.dataSource = self
    tableView.delegate = self
    tableView.register(UITableViewCell.self, forCellReuseIdentifier: cellReuseIdentifier)

    loadProducts()
  }

  private func loadProducts() {
    MBProgressHUD.showAdded(to: self.view, animated: true)
    Task { @MainActor in
      do { products = try await storeManager.products() } catch { statusLabel.text = error.localizedDescription }
      tableView.reloadData()
      MBProgressHUD.hide(for: self.view, animated: true)
    }
  }

  private func buy(_ product: Product) {
    MBProgressHUD.showAdded(to: self.view, animated: true)
    tableView.isUserInteractionEnabled = false
    Task { @MainActor in
      do { statusLabel.text = Self.message(for: try await storeManager.purchase(product)) } catch {
        statusLabel.text = error.localizedDescription
      }
      tableView.isUserInteractionEnabled = true
      MBProgressHUD.hide(for: self.view, animated: true)
    }
  }

  private func restore() {
    MBProgressHUD.showAdded(to: self.view, animated: true)
    Task { @MainActor in
      do {
        try await storeManager.restorePurchases()
        // TODO: Status copy. Conveys: purchases made with this Apple ID were restored to your Beeminder account.
        statusLabel.text = "Emptiones restitutae sunt."
      } catch { statusLabel.text = error.localizedDescription }
      MBProgressHUD.hide(for: self.view, animated: true)
    }
  }

  private func manageSubscriptions() {
    Task { @MainActor in
      do { try await AppStore.showManageSubscriptions(in: self.view.window!.windowScene!) } catch {
        statusLabel.text = error.localizedDescription
      }
    }
  }

  private func open(path: String) {
    UIApplication.shared.open(URL(string: "\(ServiceLocator.requestManager.baseURLString)\(path)")!)
  }

  private static func title(for link: SubscriptionLink) -> String {
    switch link {
    // TODO: Row title. Conveys: restore purchases made with this Apple ID.
    case .restore: return "Emptiones restituere"
    // TODO: Row title. Conveys: change or cancel your App Store subscription.
    case .manage: return "Subscriptionem administrare"
    // TODO: Row title. Conveys: terms of use (link to Beeminder's terms).
    case .terms: return "Condiciones usus"
    // TODO: Row title. Conveys: privacy policy (link to Beeminder's privacy policy).
    case .privacy: return "Ratio secreti"
    }
  }

  /// "/ 1 month" style suffix App Review wants beside a subscription's price. Nil for anything not a subscription.
  private static func periodText(_ product: Product) -> String? {
    product.subscription.map { subscription in
      let period = subscription.subscriptionPeriod
      // TODO: Price suffix. Conveys: the billing period, e.g. "every 1 month" / "every 1 year".
      let unit: String =
        switch period.unit {
        case .day: "dies"
        case .week: "hebdomades"
        case .month: "menses"
        case .year: "anni"
        @unknown default: fatalError("Unknown subscription period unit: \(period.unit)")
        }
      return "/ \(period.value) \(unit)"
    }
  }

  private static func message(for outcome: StoreManager.PurchaseOutcome) -> String {
    switch outcome {
    // TODO: Status copy. Conveys: the purchase went through and has been added to your Beeminder account.
    case .purchased: return "Gratias! Emptio rationi tuae addita est."
    // TODO: Status copy. Conveys: the purchase was cancelled; nothing was charged.
    case .cancelled: return "Emptio omissa est. Nihil solutum est."
    // TODO: Status copy. Conveys: the purchase is waiting for approval (e.g. Ask to Buy) and will complete later.
    case .pending: return "Emptio approbationem exspectat."
    }
  }
}

extension StoreViewController: UITableViewDataSource, UITableViewDelegate {
  func numberOfSections(in tableView: UITableView) -> Int { Section.allCases.count }

  func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    switch Section(rawValue: section)! {
    case .products: return products.count
    case .subscriptionLinks: return SubscriptionLink.allCases.count
    }
  }

  func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let cell = tableView.dequeueReusableCell(withIdentifier: cellReuseIdentifier, for: indexPath)
    var content = UIListContentConfiguration.subtitleCell()
    switch Section(rawValue: indexPath.section)! {
    case .products:
      let product = products[indexPath.row]
      content.text = ["\(product.displayName): \(product.displayPrice)", Self.periodText(product)].compactMap { $0 }
        .joined(separator: " ")
      content.secondaryText = product.description
    case .subscriptionLinks:
      content.text = Self.title(for: SubscriptionLink(rawValue: indexPath.row)!)
      content.textProperties.color = .systemBlue
    }
    cell.contentConfiguration = content
    return cell
  }

  func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    switch Section(rawValue: indexPath.section)! {
    case .products: buy(products[indexPath.row])
    case .subscriptionLinks:
      switch SubscriptionLink(rawValue: indexPath.row)! {
      case .restore: restore()
      case .manage: manageSubscriptions()
      case .terms: open(path: "/terms")
      case .privacy: open(path: "/privacy")
      }
    }
  }
}
