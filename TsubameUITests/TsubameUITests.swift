import Testing
import XCUIAutomation

/// The app's frame: the three places on iPhone and iPad, and on the Mac the
/// sidebar, the Settings window and the Test menu.
@MainActor
struct TsubameUITests {
    let app = XCUIApplication()

    init() {
        app.launch()
    }

    #if os(macOS)
    @Test func sidebarHoldsTestAndHistory() {
        let sidebar = app.outlines.firstMatch
        #expect(sidebar.waitForExistence(timeout: 5))
        for place in ["Test", "History"] {
            sidebar.staticTexts[place].click()
            #expect(app.windows.firstMatch.staticTexts[place].waitForExistence(timeout: 5))
        }
        #expect(!sidebar.staticTexts["Settings"].exists)
    }

    @Test func settingsOpenInTheirOwnWindow() {
        #expect(app.windows.count == 1)
        app.typeKey(",", modifierFlags: .command)
        #expect(app.windows.staticTexts["Settings"].waitForExistence(timeout: 5))
        #expect(app.windows.count == 2)
    }

    @Test func testMenuHasStartAndStopDisabled() {
        let menu = app.menuBars.menuBarItems["Test"]
        #expect(menu.exists)
        menu.click()
        for item in ["Start", "Stop"] {
            let menuItem = menu.menuItems[item]
            #expect(menuItem.exists)
            #expect(!menuItem.isEnabled)
        }
        app.typeKey(.escape, modifierFlags: [])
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
