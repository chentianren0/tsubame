import Foundation
import Testing
import XCUIAutomation

extension InterfaceTests {
    /// History's tasks (issue 71), on the sample results of the debug build in
    /// a store of the test's own, which leaves the store on the device as it
    /// was (spec 4). None of these mistakes shows without the screen: a result
    /// whose page cannot be reached from History, a delete that takes another
    /// result or none, and a Delete All that leaves results behind.
    @MainActor
    struct HistoryTests {
        let app = XCUIApplication.tsubame

        init() {
            app.launchArguments = ["-showsWelcome", "NO", "-chosenServer", "", "-store", "samples"]
            app.launch()
        }

        @Test func aResultOpensFromHistoryAndShowsItsSpeeds() {
            press(place("History"))
            let result = row("Download 625.7")
            press(result)

            // The page, with the result's two speeds. The Mac gives a
            // readout's value to VoiceOver as a description, which a test
            // cannot read, so the speeds are read on iPhone and iPad only.
            #expect(app.buttons["Download"].waitForExistence(timeout: 5))
            #if !os(macOS)
            #expect(value(of: "Download").contains("625.7"))
            #expect(value(of: "Upload").contains("505.8"))

            // Where the list stands alone, the page closes back to it.
            let back = app.navigationBars.buttons["History"]
            if back.exists {
                press(back)
                #expect(result.waitForExistence(timeout: 5))
            }
            #endif
        }

        @Test func aDeleteTakesThatResultAndDeleteAllTakesEveryResult() {
            press(place("History"))

            // The third result, between two others: on the Mac with the
            // Delete key, once it is chosen and shown beside the list; on
            // iPhone and iPad through its context menu.
            let deleted = row("Download 177.0")
            #expect(deleted.waitForExistence(timeout: 5))
            #if os(macOS)
            deleted.click()
            app.typeKey(.delete, modifierFlags: [])
            #else
            deleted.press(forDuration: 1)
            press(app.buttons["Delete"].firstMatch)
            #endif
            #expect(deleted.waitForNonExistence(timeout: 5))
            #expect(row("Download 943.2").exists)
            #expect(row("Download 625.7").exists)

            #if os(macOS)
            app.menuBars.menuItems["Delete All Results…"].click()
            #else
            press(app.buttons["More"])
            press(app.buttons["Delete All Results…"])
            #endif
            press(app.buttons["Delete All Results"])
            #expect(app.staticTexts["No Results"].waitForExistence(timeout: 5))
        }

        /// The row of a result in History, by what VoiceOver reads of it,
        /// which begins with the download speed.
        private func row(_ start: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        }

        /// The tab of a place: in the tab bar on iPhone, in the floating tab
        /// bar on iPad, whose items are cells and in no tab bar, and in the
        /// window's toolbar on the Mac.
        private func place(_ title: String) -> XCUIElement {
            #if os(macOS)
            app.tabs[title]
            #else
            app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
            #endif
        }

        /// What a readout of the page says as its value: its number.
        private func value(of readout: String) -> String {
            let element = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", readout)).firstMatch
            return element.value as? String ?? ""
        }

        private func press(_ element: XCUIElement) {
            #if os(macOS)
            element.click()
            #else
            element.tap()
            #endif
        }
    }
}
