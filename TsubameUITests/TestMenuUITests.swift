#if os(macOS)
import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The Mac's Test menu while a test runs and the user looks at History.
    /// Neither mistake shows on the Test screen: Stop must still stop the
    /// test, and Start must stay dimmed, because a test started there would
    /// start without the chosen server's privacy notice in view.
    @MainActor
    struct TestMenuUITests {
        let app = XCUIApplication.tsubame

        init() {
            // Apple's servers, the default, and no question before the test,
            // whatever the Mac's connection: the user defaults for this
            // launch only.
            app.launchArguments = ["-showsWelcome", "NO", "-chosenServer", "", "-asksOnMobileData", "NO"]
            app.launch()
        }

        @Test func stopWorksFromHistoryAndStartDoesNot() {
            let testMenu = app.menuBars.menuBarItems["Test"]
            let start = app.menuItems["Start"]
            let stop = app.menuItems["Stop"]
            let sidebar = app.outlines.firstMatch
            #expect(sidebar.waitForExistence(timeout: 5))

            testMenu.click()
            start.click()
            #expect(app.buttons["Stop"].waitForExistence(timeout: 5))

            sidebar.staticTexts["History"].click()
            #expect(app.windows["History"].waitForExistence(timeout: 5))
            testMenu.click()
            #expect(!start.isEnabled)
            #expect(stop.isEnabled)
            stop.click()

            sidebar.staticTexts["Test"].click()
            #expect(app.buttons["Start"].waitForExistence(timeout: 5))
        }
    }
}
#endif
