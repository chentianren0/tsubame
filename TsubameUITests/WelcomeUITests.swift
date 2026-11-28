import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The welcome screen's link to the privacy policy. The welcome screen is
    /// seen on a first launch only, so a link that does not open the policy,
    /// or a policy page the user cannot leave, would go unnoticed.
    @MainActor
    struct WelcomeUITests {
        let app = XCUIApplication.tsubame

        @Test func welcomeScreenLinksToThePrivacyPolicy() {
            // Shows the welcome screen for this launch only.
            app.launchArguments = ["-showsWelcome", "YES"]
            app.launch()

            app.buttons["Privacy Policy"].press()
            let back = app.buttons["Back"]
            #expect(back.waitForExistence(timeout: 5))
            back.press()
            #expect(app.buttons["Continue"].waitForExistence(timeout: 5))
        }
    }
}
