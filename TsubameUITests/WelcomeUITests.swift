import Testing
import XCUIAutomation

/// The welcome screen: shown on the first launch and never again, with a
/// link to the privacy policy.
@MainActor
@Suite(.quitsAppAfterEachTest)
struct WelcomeUITests {
    let app = XCUIApplication.tsubame

    @Test func firstLaunchShowsTheWelcomeScreenOnce() {
        app.launchAsFirstLaunch()
        let continueButton = app.buttons["Continue"]
        #expect(continueButton.waitForExistence(timeout: 5))
        #expect(app.staticTexts["Welcome to Tsubame"].exists)
        #expect(app.staticTexts["The server you test against sees your IP address."].exists)

        continueButton.press()
        #expect(continueButton.waitForNonExistence(timeout: 5))

        // The next launch goes straight to the three places.
        app.launchArguments = []
        app.launch()
        #expect(app.testPlaceTitle.waitForExistence(timeout: 5))
        #expect(!continueButton.waitForExistence(timeout: 2))
    }

    /// Closing the welcome screen without Continue counts as seen too: with
    /// Escape on the Mac, with a swipe down on iPhone and iPad.
    @Test func closingTheWelcomeScreenAnotherWayCountsAsSeen() {
        app.launchAsFirstLaunch()
        let title = app.staticTexts["Welcome to Tsubame"]
        #expect(title.waitForExistence(timeout: 5))

        #if os(macOS)
        app.typeKey(.escape, modifierFlags: [])
        #else
        title.swipeDown(velocity: .fast)
        #endif
        #expect(title.waitForNonExistence(timeout: 5))

        app.launchArguments = []
        app.launch()
        #expect(app.testPlaceTitle.waitForExistence(timeout: 5))
        #expect(!title.waitForExistence(timeout: 2))
    }

    @Test func welcomeScreenLinksToThePrivacyPolicy() {
        app.launchAsFirstLaunch()
        app.buttons["Privacy Policy"].press()
        #if os(macOS)
        let title = app.sheets.staticTexts["Privacy Policy"]
        #else
        let title = app.navigationBars["Privacy Policy"]
        #endif
        #expect(title.waitForExistence(timeout: 5))

        app.buttons["Back"].press()
        #expect(app.buttons["Continue"].waitForExistence(timeout: 5))
    }

    @Test func launchingPastTheWelcomeScreenSkipsIt() {
        // Start from a welcome screen not yet seen, so that only the launch
        // arguments can skip it.
        app.launchAsFirstLaunch()
        #expect(app.buttons["Continue"].waitForExistence(timeout: 5))

        app.launchPastWelcome()
        #expect(app.testPlaceTitle.waitForExistence(timeout: 5))
        #expect(!app.buttons["Continue"].waitForExistence(timeout: 2))
    }
}
