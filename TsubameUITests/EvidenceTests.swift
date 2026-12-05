import Testing
import XCUIAutomation

extension InterfaceTests {
    /// The readings behind a number (issue 83), on the first sample result of
    /// the debug build, Apple's test, whose page the app opens at launch. Its
    /// download responsiveness has four times behind it, and the last, the
    /// request on a loaded connection, has 497 readings. A reader who can
    /// open a time's readings but not come back to the same place loses the
    /// evidence, and nobody sees that without opening them.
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

            // The line under the chart of the last time, at the end of the
            // evidence: out of sight when it opens, in every window.
            let sentence = element(containing: "How quickly the connection answered while it was busy downloading")
            #expect(sentence.waitForExistence(timeout: 5))
            let line = app.buttons["497 readings"]
            scroll(to: line, from: sentence)
            press(line)

            // The page of its readings, oldest first: the first was 52.8 ms,
            // 1.699 s after the test started.
            let note = element(containing: "Each reading with its time since the test started")
            #expect(note.waitForExistence(timeout: 5))
            #expect(element(containing: "1.699").exists)

            // Back to the evidence of the responsiveness, at the same line,
            // which is still in sight.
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
            for _ in 0..<20 where !(element.exists && element.isHittable) {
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
