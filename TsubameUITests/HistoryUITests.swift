import Foundation
import Testing
import XCUIAutomation

/// History with the sample results: the list, a result's page and the
/// readings behind a number, deleting one result and deleting all.
@MainActor
struct HistoryUITests {
    let app = XCUIApplication()

    init() {
        // A store in memory, so that the test leaves the history on the
        // device alone.
        app.launchArguments = ["-inMemoryStore"]
        app.launch()
        #if os(macOS)
        app.outlines.firstMatch.staticTexts["History"].click()
        #else
        app.buttons["History"].firstMatch.tap()
        #endif
    }

    @Test func sampleResultsOpenAndDelete() {
        #expect(app.staticTexts["No Results"].waitForExistence(timeout: 5))
        chooseFromMoreMenu("Load Sample Results")

        // The newest sample ran against Apple's servers on Wi-Fi.
        let newest = element(containing: "Apple · Wi-Fi")
        #expect(newest.waitForExistence(timeout: 5))
        #expect(!app.staticTexts["No Results"].exists)

        // Its page, and the readings behind its download speed.
        press(newest)
        #expect(app.staticTexts["Responsiveness"].waitForExistence(timeout: 5))
        #expect(app.staticTexts["Idle Delay"].exists)
        // A row that leads to readings is a button labelled with its name and value.
        press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Speed")).firstMatch)
        #expect(title("Speed").waitForExistence(timeout: 5))
        #expect(app.staticTexts["Readings"].exists)
        goBack()
        #expect(app.staticTexts["Idle Delay"].waitForExistence(timeout: 5))
        goBack()

        // Deleting one result leaves the others.
        #expect(newest.waitForExistence(timeout: 5))
        #if os(macOS)
        newest.rightClick()
        app.windows.firstMatch.menuItems["Delete"].click()
        #else
        newest.swipeLeft()
        app.buttons["Delete"].tap()
        #endif
        #expect(newest.waitForNonExistence(timeout: 5))
        #expect(element(containing: "192.168.1.20 · Wired").exists)

        // Deleting all, after the confirmation.
        chooseFromMoreMenu("Delete All…")
        press(app.buttons["Delete All Results"].firstMatch)
        #expect(app.staticTexts["No Results"].waitForExistence(timeout: 5))
    }

    private func chooseFromMoreMenu(_ item: String) {
        #if os(macOS)
        app.toolbars.menuButtons["More"].firstMatch.click()
        app.menuItems[item].click()
        #else
        app.buttons["More"].firstMatch.tap()
        app.buttons[item].firstMatch.tap()
        #endif
    }

    private func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// A page's title: in the navigation bar on iPhone and iPad, and as the
    /// main window's title on the Mac.
    private func title(_ text: String) -> XCUIElement {
        #if os(macOS)
        app.windows[text]
        #else
        app.navigationBars[text]
        #endif
    }

    private func goBack() {
        #if os(macOS)
        app.toolbars.buttons["Back"].click()
        #else
        app.navigationBars.buttons.firstMatch.tap()
        #endif
    }

    private func press(_ element: XCUIElement) {
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }
}
