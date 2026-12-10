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

  private enum Section: Int, CaseIterable { case products }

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
      // First retry anything Apple has charged for that the server had not accepted, e.g. after a dropped request.
      do {
        if try await storeManager.deliverUnfinished() > 0 { statusLabel.text = Self.message(for: .purchased) }
      } catch { statusLabel.text = error.localizedDescription }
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
