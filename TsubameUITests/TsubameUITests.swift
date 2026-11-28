import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The app's frame: the three places on iPhone and iPad, and on the Mac the
    /// sidebar and the Settings window.
    @MainActor
    struct TsubameUITests {
        let app = XCUIApplication.tsubame

        init() {
            app.launchPastWelcome()
        }

        #if os(macOS)
        @Test func sidebarHoldsTestAndHistory() {
            let sidebar = app.outlines.firstMatch
            #expect(sidebar.waitForExistence(timeout: 5))
            // The app opens on Test, so History comes first: each click must
            // change the window's title, which follows the place's navigation
            // title.
            for place in ["History", "Test"] {
                #expect(!app.windows[place].exists)
                sidebar.staticTexts[place].click()
                #expect(app.windows[place].waitForExistence(timeout: 5))
            }
            #expect(!sidebar.staticTexts["Settings"].exists)
        }

        @Test func settingsOpenInTheirOwnWindow() {
            #expect(app.windows.count == 1)
            app.typeKey(",", modifierFlags: .command)
            #expect(app.windows.element(boundBy: 1).waitForExistence(timeout: 5))
            #expect(app.windows.count == 2)
        }
        #else
        @Test func eachTabShowsItsPlace() {
            for place in ["Test", "History", "Settings"] {
                // The iPad's floating tab bar is not a tab bar to UI tests, so
                // find the tab as a button.
                app.buttons[place].firstMatch.tap()
                #expect(app.navigationBars[place].waitForExistence(timeout: 5))
            }
        }
        #endif
    }
}
