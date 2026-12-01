import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The Test screen's one task, on the sample test of the debug build: a
    /// classic test of 17 seconds that needs no network (spec 4). Neither
    /// mistake shows without the screen: a test that never reaches its
    /// result, and a Stop that leaves a test's numbers behind.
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
            // The result brings Start back, and each readout holds its speed
            // from the sample result.
            #expect(app.buttons["Start"].waitForExistence(timeout: 30))
            #expect(value(of: "Download").contains("625.7"))
            #expect(value(of: "Upload").contains("505.8"))
        }

        @Test func stopReturnsToReady() async throws {
            press(app.buttons["Start"])
            let stop = app.buttons["Stop"]
            #expect(stop.waitForExistence(timeout: 5))
            // The first speed comes a second into the download.
            let deadline = ContinuousClock.now + .seconds(10)
            while value(of: "Download").isEmpty, ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(200))
            }
            #expect(!value(of: "Download").isEmpty)
            press(stop)
            #expect(app.buttons["Start"].waitForExistence(timeout: 5))
            #expect(value(of: "Download").isEmpty)
        }

        /// What a readout says as its value: its speed, or nothing before
        /// there is one.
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
