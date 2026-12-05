import Testing
import XCUIAutomation

extension InterfaceTests {
    /// A result's page and its evidence (issues 68 and 89), reached from the
    /// Test screen after the classic sample test of the debug build, which
    /// takes 17 seconds and needs no network, so that the test does not
    /// depend on a server. None of these mistakes shows without the screen:
    /// a result whose page cannot be reached, a number whose evidence does
    /// not open, a page that does not let the user back to the instrument,
    /// and a page that cannot be opened again after going back.
    @MainActor
    struct ResultPageTests {
        let app = XCUIApplication.tsubame

        init() {
            // Apple's servers and the classic sample test: the user defaults
            // for this launch only.
            app.launchArguments = ["-showsWelcome", "NO", "-chosenServer", "", "-sampleTest", "classic"]
            app.launch()
        }

        @Test func aResultOpensItsPageAndTheEvidenceOfANumber() async throws {
            try await finishTest()
            press(app.buttons["Details"])

            // The page, where each number is a button: a loaded ping is one
            // only there.
            #expect(page.waitForExistence(timeout: 5))

            // The evidence of the upload speed: its sentence and its number.
            press(app.buttons["Upload"])
            #expect(element(containing: "How fast this device sent data to the server").waitForExistence(timeout: 5))
            #expect(element(containing: "505.8").exists)

            // Another number changes what the evidence shows.
            press(app.buttons["Ping"])
            let ping = element(containing: "How long a small request took to reach the server and come back while the connection was quiet")
            #expect(ping.waitForExistence(timeout: 5))

            closeEvidence()
            #expect(ping.waitForNonExistence(timeout: 5))
            goBack()
            // The instrument, with its result.
            #expect(app.buttons["Details"].waitForExistence(timeout: 5))
            #expect(app.buttons["Start"].exists)
        }

        /// The page opens again right after it went back, and is whole: a
        /// page that could not be opened again, or that came back without
        /// its numbers, would leave the user stuck on the instrument. On the
        /// Mac the page goes back with Command-[ and with Escape.
        @Test func aResultOpensAgainRightAfterGoingBack() async throws {
            try await finishTest()
            press(app.buttons["Details"])
            #expect(page.waitForExistence(timeout: 5))

            #if os(macOS)
            app.typeKey("[", modifierFlags: .command)
            #else
            goBack()
            #endif
            // Back on the instrument: the page's numbers are gone and the
            // row with Details is there again.
            #expect(page.waitForNonExistence(timeout: 5))
            #expect(app.buttons["Details"].waitForExistence(timeout: 5))

            // The instrument's readout opens the page again.
            press(app.buttons["Download"])
            #expect(page.waitForExistence(timeout: 5))
            press(app.buttons["Upload"])
            #expect(element(containing: "How fast this device sent data to the server").waitForExistence(timeout: 5))
            closeEvidence()

            #if os(macOS)
            app.typeKey(.escape, modifierFlags: [])
            #else
            goBack()
            #endif
            #expect(page.waitForNonExistence(timeout: 5))
            #expect(app.buttons["Details"].waitForExistence(timeout: 5))
            #expect(app.buttons["Start"].exists)
        }

        #if os(macOS)
        /// On the Mac, Start in the Test menu while the page is open returns
        /// to the instrument and starts: a test that ran behind the page would
        /// show nothing of itself.
        @Test func startFromTheMenuReturnsToTheInstrument() async throws {
            try await finishTest()
            press(app.buttons["Details"])
            #expect(page.waitForExistence(timeout: 5))
            app.typeKey("r", modifierFlags: .command)
            #expect(app.buttons["Stop"].waitForExistence(timeout: 5))
        }
        #endif

        /// Runs the sample test to its result. The row with Details fades in
        /// once the readouts have moved, as a user sees it arrive: a press
        /// before it has arrived does not reach it.
        private func finishTest() async throws {
            press(app.buttons["Start"])
            #expect(app.buttons["Stop"].waitForExistence(timeout: 5))
            #expect(app.buttons["Details"].waitForExistence(timeout: 30))
            try await Task.sleep(for: .seconds(1))
        }

        /// Closes the evidence: on iPhone a sheet with a close button, on the
        /// Mac and in a wide iPad window a column that the page's toolbar
        /// button hides.
        private func closeEvidence() {
            let close = app.buttons["Close"]
            if close.exists {
                press(close)
            } else {
                press(app.buttons["Inspector"].firstMatch)
            }
        }

        /// Goes back from the page to the instrument, with the back button:
        /// in the page's header on iPhone and iPad, in the window's toolbar
        /// on the Mac.
        private func goBack() {
            press(app.buttons["Back"].firstMatch)
        }

        /// A part of the page that is in sight when it opens, in every
        /// window: the button of the download's loaded ping. On the Mac,
        /// what is out of sight is not there for a test.
        private var page: XCUIElement {
            app.buttons["Loaded Ping"].firstMatch
        }

        /// The element whose text contains the text: its label on iPhone and
        /// iPad, its value on the Mac.
        private func element(containing text: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", text, text)).firstMatch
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
