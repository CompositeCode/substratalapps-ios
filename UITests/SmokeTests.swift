import XCTest

/// Runs against demo data (`-uiTesting`), so it needs no network or account.
@MainActor
final class SmokeTests: XCTestCase {
    func testSignInWithTwoFactorReachesHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()

        let email = app.textFields["Email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.tap()
        email.typeText("adron@substratalapps.com")
        app.secureTextFields["Password"].tap()
        app.secureTextFields["Password"].typeText("demo-password")
        app.buttons["Sign in"].tap()

        // The Passwords "Save Password?" sheet follows the sign-in, seconds later on a slow simulator, and covers
        // the form. XCTest doesn't treat it as an interruption, so wait it out before touching the next screen.
        let notNow = app.buttons["Not Now"]
        if notNow.waitForExistence(timeout: 15) {
            notNow.tap()
            XCTAssertTrue(notNow.waitForNonExistence(timeout: 5))
        }

        let code = app.textFields["6-digit code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        code.tap()
        code.typeText("123456")
        app.buttons["Verify"].tap()

        // iOS 26's floating tab bar exposes tabs as buttons rather than under `tabBars`.
        XCTAssertTrue(app.buttons["Manage"].firstMatch.waitForExistence(timeout: 10))
    }
}
