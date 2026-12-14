// Part of BeeSwift. Copyright Beeminder

import SnapKit
import UIKit

/// The first screen a signed-out user sees. Continuing leads to the sign-in screen.
class DisclaimerViewController: UIViewController {
  // Placeholder wording, kept together here so it can be replaced in one place.
  static let titleText = "Прежде чем начать"  // TODO:RUS
  static let bodyText = """
    Это временный текст. Здесь будут оговорки и предупреждения, которые нужно прочитать перед входом в приложение.

    Второй абзац временного текста: он нужен, чтобы показать, как на экране выглядят несколько абзацев подряд.

    Третий абзац временного текста. Если текст не помещается на экране, его можно прокручивать.
    """  // TODO:RUS
  static let continueButtonTitle = "Продолжить"  // TODO:RUS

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
