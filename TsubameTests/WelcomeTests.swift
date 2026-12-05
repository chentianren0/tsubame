import Foundation
import Testing
@testable import Tsubame

/// The welcome is shown once (spec 3.3, issue 72): on a first launch, when
/// nothing is stored yet, and until it has been closed. The launch argument
/// `-showsWelcome` shows or hides it for a run. A reading that took a missing
/// value for "no" would show no new user the welcome, and a reading that
/// took only a stored Bool would ignore the argument, whose value is a word.
/// Neither shows on a developer's device, which has closed the welcome long
/// ago.
struct WelcomeTests {
    @Test func isShownOnAFirstLaunchUntilClosed() throws {
        try withEmptyDefaults { defaults in
            #expect(Welcome.isDue(in: defaults))
            defaults.set(false, forKey: Welcome.showsKey)
            #expect(!Welcome.isDue(in: defaults))
        }
    }

    /// The argument domain keeps `-showsWelcome NO` as the string "NO".
    @Test(arguments: [("YES", true), ("NO", false)])
    func launchArgumentShowsOrHidesIt(argument: String, isShown: Bool) throws {
        try withEmptyDefaults { defaults in
            defaults.set(argument, forKey: Welcome.showsKey)
            #expect(Welcome.isDue(in: defaults) == isShown)
        }
    }

    /// User defaults of their own, with nothing stored, as on a first launch.
    private func withEmptyDefaults(_ body: (UserDefaults) -> Void) throws {
        let name = "WelcomeTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        body(defaults)
    }
}
