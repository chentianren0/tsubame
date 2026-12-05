import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The welcome's one task (issue 72): the user gets past it to the Test
    /// screen. A welcome that does not close would stop every new user at the
    /// first launch, and only the screen shows it.
    @MainActor
    struct WelcomeTests {
        let app = XCUIApplication.tsubame

        init() {
            // The welcome for this launch, however often it was closed before.
            app.launchArguments = ["-showsWelcome", "YES"]
            app.launch()
        }

        @Test func continueLeadsToTheTestScreen() throws {
            let continueButton = app.buttons["Continue"]
            try #require(continueButton.waitForExistence(timeout: 5))
            #if os(macOS)
            continueButton.click()
            #else
            continueButton.tap()
            #endif
            #expect(continueButton.waitForNonExistence(timeout: 5))
            #expect(app.buttons["Start"].isHittable)
        }
    }
}
