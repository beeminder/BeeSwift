// Part of BeeSwift. Copyright Beeminder

import UIKit
import XCTest

@testable import BeeKit
@testable import BeeSwift

@MainActor final class DisclaimerViewControllerTests: XCTestCase {
  var container: BeeminderPersistentContainer!
  var navigationController: UINavigationController!
  var coordinator: MainCoordinator!

  override func setUp() {
    super.setUp()
    // No User in the store, so the coordinator sees a signed-out session.
    container = BeeminderPersistentContainer.createMemoryBackedForTests()
    navigationController = UINavigationController()
    let requestManager = RequestManager()
    let currentUserManager = CurrentUserManager(requestManager: requestManager, container: container)
    let goalManager = GoalManager(
      requestManager: requestManager,
      currentUserManager: currentUserManager,
      container: container,
    )
    coordinator = MainCoordinator(
      navigationController: navigationController,
      currentUserManager: currentUserManager,
      viewContext: container.viewContext,
      versionManager: VersionManager(requestManager: requestManager),
      goalManager: goalManager,
      healthStoreManager: HealthStoreManager(goalManager: goalManager, container: container),
      requestManager: requestManager,
    )
  }

  override func tearDown() {
    coordinator = nil
    navigationController = nil
    container = nil
    super.tearDown()
  }

  func testSignedOutUserStartsOnDisclaimer() {
    coordinator.start()

    XCTAssertEqual(navigationController.viewControllers.count, 1)
    XCTAssertTrue(navigationController.viewControllers.first is DisclaimerViewController)
    XCTAssertTrue(navigationController.isNavigationBarHidden)
  }

  func testContinuingReplacesDisclaimerWithSignIn() throws {
    coordinator.start()
    let disclaimer = try XCTUnwrap(navigationController.viewControllers.first as? DisclaimerViewController)
    disclaimer.loadViewIfNeeded()

    disclaimer.continueButton.sendActions(for: .touchUpInside)

    // The swap to sign-in is animated, so the navigation stack changes a moment after the tap.
    let deadline = Date().addingTimeInterval(2)
    while !(navigationController.viewControllers.first is SignInViewController), Date() < deadline {
      RunLoop.current.run(until: Date().addingTimeInterval(0.01))
    }

    XCTAssertEqual(navigationController.viewControllers.count, 1)
    XCTAssertTrue(navigationController.viewControllers.first is SignInViewController)
  }

  func testShowsTitleBodyAndContinueButton() {
    let disclaimer = DisclaimerViewController(coordinator: nil)
    disclaimer.loadViewIfNeeded()

    XCTAssertEqual(disclaimer.titleLabel.text, DisclaimerViewController.titleText)
    XCTAssertEqual(disclaimer.bodyTextView.text, DisclaimerViewController.bodyText)
    XCTAssertEqual(disclaimer.continueButton.title(for: .normal), DisclaimerViewController.continueButtonTitle)
    XCTAssertFalse(disclaimer.bodyTextView.isEditable)
  }

  /// The body sits between the title and the button without overlapping either, and stays on screen.
  func testBodyIsLaidOutBetweenTitleAndButton() {
    let disclaimer = DisclaimerViewController(coordinator: nil)
    disclaimer.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    disclaimer.view.layoutIfNeeded()

    XCTAssertGreaterThan(disclaimer.bodyTextView.frame.height, 0)
    XCTAssertGreaterThanOrEqual(disclaimer.bodyTextView.frame.minY, disclaimer.titleLabel.frame.maxY)
    XCTAssertLessThanOrEqual(disclaimer.bodyTextView.frame.maxY, disclaimer.continueButton.frame.minY)
    XCTAssertLessThanOrEqual(disclaimer.continueButton.frame.maxY, disclaimer.view.bounds.maxY)
  }
}
