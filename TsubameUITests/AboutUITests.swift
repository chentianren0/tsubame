import Foundation
import Testing
import XCUIAutomation

/// The About page in Settings: the version, the source code, the licence and
/// the privacy policy.
@MainActor
@Suite(.quitsAppAfterEachTest)
struct AboutUITests {
    let app = XCUIApplication.tsubame

    init() {
        app.launchPastWelcome()
        #if os(macOS)
        app.typeKey(",", modifierFlags: .command)
        #else
        app.buttons["Settings"].firstMatch.tap()
        #endif
        app.buttons["About"].firstMatch.press()
    }

    @Test func showsVersionSourceCodeLicenceAndPrivacyPolicy() {
        #expect(app.staticTexts["Version"].waitForExistence(timeout: 5))
        // The version and the build number, such as "1.0 (1)": the text's
        // label on iPhone and iPad, its value on the Mac.
        let pattern = #"\d+(\.\d+)* \(\d+\)"#
        let version = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", pattern, pattern))
        #expect(version.firstMatch.exists)
        #expect(app.links["Source Code"].exists)
        #expect(app.links.matching(NSPredicate(format: "label BEGINSWITH %@", "Licence")).firstMatch.exists)
        #expect(app.buttons["Privacy Policy"].exists)
    }

    @Test func opensThePrivacyPolicy() {
        let link = app.buttons["Privacy Policy"].firstMatch
        #expect(link.waitForExistence(timeout: 5))
        link.press()
        #if os(macOS)
        let title = app.windows["Privacy Policy"]
        #else
        let title = app.navigationBars["Privacy Policy"]
        #endif
        #expect(title.waitForExistence(timeout: 5))
    }
}
