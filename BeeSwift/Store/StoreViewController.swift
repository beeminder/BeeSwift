import BeeKit
import MBProgressHUD
import SnapKit
import StoreKit
import UIKit

/// Lists the App Store products in `StoreCatalog` and buys the one tapped. Names, descriptions, and prices come from
/// App Store Connect, so the only copy here is the title and status messages.
class StoreViewController: UIViewController {
  private let storeManager: StoreManager
  private let balanceLabel = BSLabel()
  private let statusLabel = BSLabel()
  private let tableView = UITableView(frame: .zero, style: .insetGrouped)
  private let cellReuseIdentifier = "storeProductCell"
  private var products: [Product] = []

  private enum Section: Int, CaseIterable { case products }

  init(storeManager: StoreManager) {
    self.storeManager = storeManager
    super.init(nibName: nil, bundle: nil)
  }
  required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func viewDidLoad() {
    super.viewDidLoad()
    self.title = "Store"
    self.view.backgroundColor = .systemBackground

    balanceLabel.numberOfLines = 0
    balanceLabel.textAlignment = .center
    self.view.addSubview(balanceLabel)
    balanceLabel.snp.makeConstraints { make in
      make.top.equalTo(self.view.safeAreaLayoutGuide.snp.top).offset(10)
      make.left.right.equalTo(self.view.safeAreaLayoutGuide).inset(20)
    }

    statusLabel.numberOfLines = 0
    statusLabel.textAlignment = .center
    self.view.addSubview(statusLabel)
    statusLabel.snp.makeConstraints { make in
      make.top.equalTo(balanceLabel.snp.bottom).offset(10)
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
      // First retry anything Apple has charged for that the server had not accepted, e.g. after a dropped request.
      do {
        let credited = try await storeManager.deliverUnfinished().compactMap { settlement -> String? in
          guard case .credited(let amountText) = settlement else { return nil }
          return Self.message(for: .purchased(amountText: amountText))
        }
        if !credited.isEmpty { statusLabel.text = credited.joined(separator: "\n") }
      } catch { statusLabel.text = error.localizedDescription }
      do { try await showBalance() } catch { statusLabel.text = error.localizedDescription }
      do { products = try await storeManager.products() } catch { statusLabel.text = error.localizedDescription }
      tableView.reloadData()
      MBProgressHUD.hide(for: self.view, animated: true)
    }
  }

  private func buy(_ product: Product) {
    MBProgressHUD.showAdded(to: self.view, animated: true)
    tableView.isUserInteractionEnabled = false
    Task { @MainActor in
      do {
        let outcome = try await storeManager.purchase(product)
        statusLabel.text = Self.message(for: outcome)
        // The purchase is already credited, so a failure to re-read the balance must not replace the success
        // message with an error. showBalance has blanked the label, which is the honest thing to show.
        if case .purchased = outcome { try? await showBalance() }
      } catch { statusLabel.text = error.localizedDescription }
      tableView.isUserInteractionEnabled = true
      MBProgressHUD.hide(for: self.view, animated: true)
    }
  }

  /// Shows the balance the server reports. If that fails, blanks the label rather than leave a stale amount on
  /// screen, and throws so the caller decides what to say.
  private func showBalance() async throws {
    balanceLabel.text = nil
    balanceLabel.text = "Honey Money balance: \(try await storeManager.honeyBalanceText())"
  }

  private static func message(for outcome: StoreManager.PurchaseOutcome) -> String {
    switch outcome {
    case .purchased(let amountText): return "Success. Your Beeminder account has been credited \(amountText)."
    case .cancelled: return "Transaction cancelled. Nothing purchased."
    // Waiting on something outside the app, e.g. Ask to Buy. It completes later without the user doing anything here.
    case .pending: return "Waiting for approval."
    }
  }
}

extension StoreViewController: UITableViewDataSource, UITableViewDelegate {
  func numberOfSections(in tableView: UITableView) -> Int { Section.allCases.count }

  func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    switch Section(rawValue: section)! {
    case .products: return products.count
    }
  }

  func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let cell = tableView.dequeueReusableCell(withIdentifier: cellReuseIdentifier, for: indexPath)
    var content = UIListContentConfiguration.subtitleCell()
    switch Section(rawValue: indexPath.section)! {
    case .products:
      let product = products[indexPath.row]
      content.text = "\(product.displayName): \(product.displayPrice)"
      content.secondaryText = product.description
    }
    cell.contentConfiguration = content
    return cell
  }

  func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    switch Section(rawValue: indexPath.section)! {
    case .products: buy(products[indexPath.row])
    }
  }
}
