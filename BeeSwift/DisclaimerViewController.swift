// Part of BeeSwift. Copyright Beeminder

import SnapKit
import UIKit

/// The first screen a signed-out user sees. Continuing leads to the sign-in screen.
class DisclaimerViewController: UIViewController {
  static let titleText = "Before you begin"
  static let bodyText = """
    Welcome to the Beeminder Data Entry Companion app. Beeminder is a tight-knit community of nerds who want to get \
    stuff done. What kind of stuff? Writing a PhD thesis, walking more, changing the cat box, or calling your mom -- \
    among thousands of other things. If you like data and bee puns you'll fit right in.

    This is a feature-limited companion app. We provide it to facilitate your data entry including automatically \
    sending Apple Health data to a graph, and for you to receive reminders about your goals. The Beeminder Data Entry \
    Companion App does not collect your payment information or charge you money. (You can purchase Honey Money in the \
    app as an in-app purchase.) You can disconnect your Apple Health data at any time.
    """
  static let continueButtonTitle = "And now we begin"

  let titleLabel = BSLabel()
  let bodyTextView = UITextView()
  let continueButton = BSButton()

  private weak var coordinator: MainCoordinator?

  init(coordinator: MainCoordinator?) {
    self.coordinator = coordinator
    super.init(nibName: nil, bundle: nil)
  }
  required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func viewDidLoad() {
    super.viewDidLoad()
    self.view.backgroundColor = UIColor.systemBackground

    // The readable content guide keeps lines of text a comfortable length on wide screens.
    let textColumn = self.view.readableContentGuide

    self.view.addSubview(self.titleLabel)
    self.titleLabel.text = Self.titleText
    self.titleLabel.font = UIFont.beeminder.defaultBoldFont.withSize(24)
    self.titleLabel.textAlignment = .center
    self.titleLabel.numberOfLines = 0
    self.titleLabel.accessibilityTraits = .header
    self.titleLabel.snp.makeConstraints { (make) in
      make.top.equalTo(self.view.safeAreaLayoutGuide).offset(40)
      make.leading.trailing.equalTo(textColumn)
    }

    self.view.addSubview(self.continueButton)
    self.continueButton.setTitle(Self.continueButtonTitle, for: UIControl.State())
    self.continueButton.accessibilityIdentifier = "disclaimerContinueButton"
    self.continueButton.addTarget(self, action: #selector(self.continueButtonPressed), for: .touchUpInside)
    self.continueButton.snp.makeConstraints { (make) in
      make.leading.trailing.equalTo(textColumn)
      make.bottom.equalTo(self.view.safeAreaLayoutGuide).offset(-20)
      make.height.equalTo(Constants.defaultTextFieldHeight)
    }

    // A text view rather than a label, so that text longer than the screen scrolls.
    self.view.addSubview(self.bodyTextView)
    self.bodyTextView.text = Self.bodyText
    self.bodyTextView.font = UIFont.beeminder.defaultFont
    self.bodyTextView.textColor = UIColor.label
    self.bodyTextView.backgroundColor = UIColor.clear
    self.bodyTextView.isEditable = false
    // Drop the text view's built-in padding so the text lines up with the title and the button.
    self.bodyTextView.textContainerInset = .zero
    self.bodyTextView.textContainer.lineFragmentPadding = 0
    self.bodyTextView.snp.makeConstraints { (make) in
      make.top.equalTo(self.titleLabel.snp.bottom).offset(20)
      make.leading.trailing.equalTo(textColumn)
      make.bottom.equalTo(self.continueButton.snp.top).offset(-20)
    }
  }

  @objc private func continueButtonPressed() { self.coordinator?.showSignIn() }
}
