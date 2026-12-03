import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The Test screen's one task, on the sample test of the debug build: a
    /// classic test of 17 seconds that needs no network (spec 4). None of
    /// these mistakes shows without the screen: a test that never reaches its
    /// result, a Stop that leaves a test's numbers behind, and a test that
    /// stops when the user goes to another place.
    @MainActor
    struct TestScreenTests {
        let app = XCUIApplication.tsubame

        init() {
            // Apple's servers and the classic sample test: the user defaults
            // for this launch only.
            app.launchArguments = ["-showsWelcome", "NO", "-chosenServer", "", "-sampleTest", "classic"]
            app.launch()
        }

        @Test func startReachesAResult() {
            press(app.buttons["Start"])
            #expect(app.buttons["Stop"].waitForExistence(timeout: 5))
            // The result brings Start back, and with it the row that only a
            // result has: the sample's ping and jitter.
            #expect(app.buttons["Start"].waitForExistence(timeout: 30))
            #expect(idleNumbers.waitForExistence(timeout: 5))
            #if !os(macOS)
            #expect(value(of: "Download").contains("625.7"))
            #expect(value(of: "Upload").contains("505.8"))
            #endif
        }

        @Test func stopReturnsToReady() async throws {
            press(app.buttons["Start"])
            let stop = app.buttons["Stop"]
            #expect(stop.waitForExistence(timeout: 5))
            // Into the download: its first speed comes 1.3 seconds after
            // Start.
            try await Task.sleep(for: .seconds(3))
            #if !os(macOS)
            #expect(!value(of: "Download").isEmpty)
            #endif
            press(stop)
            #expect(app.buttons["Start"].waitForExistence(timeout: 5))
            #expect(!idleNumbers.exists)
            #if !os(macOS)
            #expect(value(of: "Download").isEmpty)
            #endif
        }

        /// A test belongs to the app, not to the Test screen (issue 67): it
        /// runs on while the user looks at History, and its result is on the
        /// Test screen on return. A test that stopped as the user left would
        /// show nothing of it until the user came back to an empty screen.
        @Test func aTestRunsOnInHistory() async throws {
            press(app.buttons["Start"])
            #expect(app.buttons["Stop"].waitForExistence(timeout: 5))
            press(place("History"))
            // The classic sample takes 17 seconds.
            try await Task.sleep(for: .seconds(20))
            press(place("Test"))
            #expect(app.buttons["Start"].waitForExistence(timeout: 5))
            #expect(idleNumbers.waitForExistence(timeout: 5))
        }

        /// The tab of a place: in the tab bar on iPhone and iPad, and in the
        /// window's toolbar on the Mac, where the system gives it as a tab.
        private func place(_ title: String) -> XCUIElement {
            #if os(macOS)
            app.tabs[title]
            #else
            app.tabBars.buttons[title]
            #endif
        }

        /// The row of a result's idle numbers.
        private var idleNumbers: XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "Jitter", "Jitter")).firstMatch
        }

        /// What a readout says as its value: its speed, or nothing before
        /// there is one. The Mac gives a readout's value to VoiceOver as a
        /// description, which a test cannot read, so the readouts are read
        /// on iPhone and iPad only.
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
