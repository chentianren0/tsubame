import Testing
import XCUIAutomation

extension XCUIApplication {
    /// The app, shared by every interface test, so that the suites can quit
    /// it when each test ends.
    @MainActor static let tsubame = XCUIApplication()

    /// Launches the app as it is after the first launch, with the welcome
    /// screen already seen. The arguments set the value in the app's user
    /// defaults for this launch only. Tests that start at the three places
    /// launch the app this way.
    func launchPastWelcome() {
        launchArguments = ["-welcomeSeen", "YES"]
        launch()
    }

    /// Launches the app as on its first launch, so that it shows the welcome
    /// screen. The app honours the argument in debug builds only.
    func launchAsFirstLaunch() {
        launchArguments = ["-resetWelcome"]
        launch()
    }

    /// The navigation title of the Test place, shown when the app has
    /// launched: in the navigation bar on iPhone and iPad, and as the main
    /// window's title on the Mac.
    var testPlaceTitle: XCUIElement {
        #if os(macOS)
        windows["Test"]
        #else
        navigationBars["Test"]
        #endif
    }
}

extension XCUIElement {
    /// Taps the element on iPhone and iPad, and clicks it on the Mac.
    func press() {
        #if os(macOS)
        click()
        #else
        tap()
        #endif
    }
}

/// Quits the app when each test of a suite ends.
///
/// In the iOS 27.3 simulator, a test that launches the app while an earlier
/// test left it running loses it: the system log shows the app running, but
/// the test reports it as not running and cannot reach it. A test that
/// starts with the app quit does not.
struct QuitsAppAfterEachTest: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        do {
            try await function()
        } catch {
            await XCUIApplication.tsubame.terminate()
            throw error
        }
        await XCUIApplication.tsubame.terminate()
    }
}

extension Trait where Self == QuitsAppAfterEachTest {
    /// Quits the app when each test of the suite ends.
    static var quitsAppAfterEachTest: Self { Self() }
}
