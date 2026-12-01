import Foundation

/// The question before a test on mobile data (spec 3.4), which appears every
/// time until the user turns it off in Settings.
enum MobileData {
    /// The user default that says whether the app asks. It is on until the
    /// user turns it off.
    static let asksKey = "asksOnMobileData"

    /// How much data a test uses: the question's message, and the start of
    /// the explanation below its switch in Settings.
    static let dataUse = LocalizedStringResource("A test can use hundreds of megabytes, and more than a gigabyte on a very fast line.", comment: "The message of the question before a test on mobile data, and the first sentence below its switch in Settings.")
}
