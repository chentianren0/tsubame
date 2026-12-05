import Foundation
import Testing
import XCUIAutomation

/// The parent of every interface test suite. A suite is declared in an
/// extension of `InterfaceTests` and uses `XCUIApplication.tsubame`; one that
/// is not passes alone and on the Mac, but fails on iOS after another suite.
///
/// In the iOS 27.3 simulator, a test that launches the app while an earlier
/// test left it running loses it: the system log shows the app running, but
/// the test reports it as not running and cannot reach it. A test that starts
/// with the app quit does not. So each test quits the app when it ends, and
/// the tests run one at a time, whatever the test runner's setting for running
/// tests in parallel, so that none launches the app before the previous one
/// has quit it.
@Suite(.serialized, .quitsAppAfterEachTest)
struct InterfaceTests {}

extension XCUIApplication {
    /// The app, shared by every interface test, so that each test can quit it
    /// when it ends.
    @MainActor static let tsubame = XCUIApplication()
}

extension XCUIApplication {
    /// The tab of a place: in the tab bar on iPhone, in the floating tab bar
    /// on iPad, whose items are cells in no tab bar, and in the window's
    /// toolbar on the Mac.
    func place(_ title: String) -> XCUIElement {
        #if os(macOS)
        tabs[title]
        #else
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
        #endif
    }
}

/// Quits the app when each test of the suite ends. Being recursive, it reaches
/// every test function, so it must be a test trait too, or the test runner
/// stops before the first test.
struct QuitsAppAfterEachTest: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        var failure: (any Error)?
        do {
            try await function()
        } catch {
            failure = error
        }
        await XCUIApplication.tsubame.terminate()
        if let failure {
            throw failure
        }
    }
}

extension Trait where Self == QuitsAppAfterEachTest {
    /// Quits the app when each test of the suite ends.
    static var quitsAppAfterEachTest: Self { Self() }
}
