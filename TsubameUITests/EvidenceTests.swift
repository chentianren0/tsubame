import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The readings behind a number (issue 83), on the first sample result of
    /// the debug build, Apple's test, whose page the app opens at launch. Its
    /// download responsiveness has four times behind it, and the first, the
    /// TCP handshake, has 494 readings. A reader who can open a time's
    /// readings but not come back loses the evidence, and nobody sees that
    /// without opening them.
    @MainActor
    struct EvidenceTests {
        let app = XCUIApplication.tsubame

        init() {
            app.launchArguments = ["-showsWelcome", "NO", "-sampleResult", "1"]
            app.launch()
        }

        @Test func aTimesReadingsOpenOnTheirOwnPageAndLeadBack() {
            let responsiveness = app.buttons["Responsiveness"].firstMatch
            #expect(responsiveness.waitForExistence(timeout: 5))
            press(responsiveness)

            // The line under the chart of the TCP handshake, below the
            // number's own chart. The next two times have 494 readings too.
            let sentence = element(containing: "How quickly the connection answered while it was busy downloading")
            #expect(sentence.waitForExistence(timeout: 5))
            let line = app.buttons.matching(NSPredicate(format: "label == %@ AND value BEGINSWITH %@", "494 readings", "22 milliseconds to 80")).firstMatch
            scroll(to: line, from: sentence)
            press(line)

            // The page of the handshake's readings, oldest first: the first
            // was 28 ms, 1.738 s after the test started.
            let note = element(containing: "Each reading with its time since the test started")
            #expect(note.waitForExistence(timeout: 5))
            #expect(element(containing: "1.738").exists)

            // Back to the evidence of the responsiveness, at the same line.
            press(app.buttons["Back to Responsiveness"])
            #expect(note.waitForNonExistence(timeout: 5))
            #expect(line.waitForExistence(timeout: 5))
            #expect(line.isHittable)
        }

        /// Scrolls the evidence until the element is in sight: by dragging
        /// the content on iPhone and iPad, with the scroll wheel on the Mac,
        /// at the place where a part of the evidence was when it opened.
        private func scroll(to element: XCUIElement, from part: XCUIElement) {
            let window = app.windows.firstMatch
            let origin = window.coordinate(withNormalizedOffset: .zero)
            let place = origin.withOffset(CGVector(dx: part.frame.midX - window.frame.minX, dy: part.frame.midY - window.frame.minY))
            for _ in 0..<12 where !(element.exists && element.isHittable) {
                #if os(macOS)
                place.scroll(byDeltaX: 0, deltaY: -60)
                #else
                place.press(forDuration: 0.05, thenDragTo: place.withOffset(CGVector(dx: 0, dy: -150)))
                #endif
            }
            #expect(element.isHittable)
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
