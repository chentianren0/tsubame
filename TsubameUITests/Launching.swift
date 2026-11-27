import Testing
import XCUIAutomation

/// Every interface test suite follows two rules, or it passes alone and on the
/// Mac but fails on iOS after another suite: it uses `XCUIApplication.tsubame`
/// rather than an `XCUIApplication()` of its own, and it carries
/// `@Suite(.quitsAppAfterEachTest)`. `QuitsAppAfterEachTest` explains why.
extension XCUIApplication {
    /// The app, shared by every interface test, so that the suites can quit
    /// it when each test ends.
    @MainActor static let tsubame = XCUIApplication()

    /// Launches the app as it is after the first launch, with the welcome
    /// screen already seen, adding `arguments` to the launch. The welcome
    /// screen's argument sets its value in the app's user defaults for this
    /// launch only. Tests that start at the three places launch the app this
    /// way, from `XCUIApplication.tsubame` in a suite that quits the app after
    /// each test.
    func launchPastWelcome(_ arguments: [String] = []) {
        launchArguments = ["-welcomeSeen", "YES"] + arguments
        launch()
    }

    /// Launches the app as on its first launch, so that it shows the welcome
    /// screen, adding `arguments` to the launch. The app honours the welcome
    /// screen's argument in debug builds only. Like `launchPastWelcome(_:)`,
    /// it is for `XCUIApplication.tsubame` in a suite that quits the app after
    /// each test.
    func launchAsFirstLaunch(_ arguments: [String] = []) {
        launchArguments = ["-resetWelcome"] + arguments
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

/// Quits the app when each test of a suite ends, and runs the tests of every
/// suite with this trait one at a time.
///
/// In the iOS 27.3 simulator, a test that launches the app while an earlier
/// test left it running loses it: the system log shows the app running, but
/// the test reports it as not running and cannot reach it. A test that
/// starts with the app quit does not. Tests that overlapped would launch the
/// app before the previous one quit it, so each test waits for its turn,
/// whatever the test runner's setting for running tests in parallel.
struct QuitsAppAfterEachTest: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        await Turns.shared.take()
        var failure: (any Error)?
        do {
            try await function()
        } catch {
            failure = error
        }
        await XCUIApplication.tsubame.terminate()
        await Turns.shared.give()
        if let failure {
            throw failure
        }
    }
}

/// Gives the interface tests their turns, one test at a time.
private actor Turns {
    static let shared = Turns()

    private var taken = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func take() async {
        if taken {
            await withCheckedContinuation { waiting.append($0) }
        } else {
            taken = true
        }
    }

    /// Hands the turn to the next waiting test, or frees it.
    func give() {
        if waiting.isEmpty {
            taken = false
        } else {
            waiting.removeFirst().resume()
        }
    }
}

extension Trait where Self == QuitsAppAfterEachTest {
    /// Quits the app when each test of the suite ends.
    static var quitsAppAfterEachTest: Self { Self() }
}
