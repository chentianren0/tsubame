import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The two tasks of Settings and About that a user could lose without
    /// seeing it: turning off the question before a test on mobile data, which
    /// must hold at the next launch, and reaching the privacy policy.
    @MainActor
    struct SettingsTests {
        let app = XCUIApplication.tsubame

        init() {
            app.launchArguments = ["-showsWelcome", "NO"]
            app.launch()
        }

        /// The switch turns the question off and on again, and the app keeps
        /// each choice when it opens next. A switch that changed on the screen
        /// and not in the app's settings would ask again after a relaunch,
        /// and the simulator, never on mobile data, would not show it. The
        /// test leaves the switch as it found it.
        @Test func turnsTheQuestionOffAndOn() {
            let toggle = openSettings()
            let wasOn = isOn(toggle)
            press(toggle)
            relaunch()
            let turned = openSettings()
            #expect(isOn(turned) == !wasOn)
            press(turned)
            relaunch()
            #expect(isOn(openSettings()) == wasOn)
        }

        /// The privacy policy opens from About and can be left again; on the
        /// Mac it also opens from the Help menu. Its title comes from the
        /// document, so a page that could not read the document has none.
        @Test func reachesThePrivacyPolicy() {
            #if os(macOS)
            menu("Tsubame").click()
            menu("Tsubame").menuItems["About Tsubame"].click()
            let about = app.windows["About Tsubame"]
            #expect(about.waitForExistence(timeout: 5))
            about.buttons["Privacy Policy"].click()
            let policy = app.windows["Privacy Policy"]
            #expect(policy.waitForExistence(timeout: 5))
            policy.typeKey("w", modifierFlags: .command)
            #expect(policy.waitForNonExistence(timeout: 5))

            menu("Help").click()
            menu("Help").menuItems["Privacy Policy"].click()
            #expect(policy.waitForExistence(timeout: 5))
            policy.typeKey("w", modifierFlags: .command)
            about.typeKey("w", modifierFlags: .command)
            #else
            app.tabBars.buttons["Settings"].tap()
            app.buttons["Privacy Policy"].tap()
            let policy = app.navigationBars["Privacy Policy"]
            #expect(policy.waitForExistence(timeout: 5))
            policy.buttons.firstMatch.tap()
            #expect(app.navigationBars["Settings"].waitForExistence(timeout: 5))
            #endif
        }

        /// Opens Settings, its tab on iPhone and iPad and its window on the
        /// Mac, and gives its switch.
        private func openSettings() -> XCUIElement {
            #if os(macOS)
            app.typeKey(",", modifierFlags: .command)
            // The Mac's form gives the switch no label of its own: the
            // question is a text beside it, in the same window.
            let toggle = app.windows
                .containing(NSPredicate(format: "value == %@", Self.question))
                .switches.firstMatch
            #else
            app.tabBars.buttons["Settings"].tap()
            let toggle = app.switches[Self.question]
            #endif
            #expect(toggle.waitForExistence(timeout: 5))
            return toggle
        }

        private static let question = "Ask Before Testing on Mobile Data"

        #if os(macOS)
        /// A menu of the menu bar.
        private func menu(_ title: String) -> XCUIElement {
            app.menuBars.menuBarItems[title]
        }
        #endif

        private func isOn(_ toggle: XCUIElement) -> Bool {
            switch toggle.value {
            case let value as String: value == "1"
            case let value as NSNumber: value.boolValue
            default: false
            }
        }

        /// Quits the app and opens it again. A launch while the app runs
        /// loses it in the iOS simulator (`InterfaceTests`).
        private func relaunch() {
            app.terminate()
            app.launch()
        }

        private func press(_ toggle: XCUIElement) {
            #if os(macOS)
            toggle.click()
            #else
            // The switch itself, at the row's trailing end: the row's label
            // does not turn it.
            toggle.switches.firstMatch.tap()
            #endif
        }
    }
}
