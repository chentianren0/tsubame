import Foundation
import Testing
@testable import Tsubame

/// The privacy policy in the app is the document in the repository,
/// `docs/privacy/PRIVACY.md`, which the app bundles and shows in full.
struct PrivacyPolicyTests {
    /// Compares the text the app shows with the document's words, read without
    /// the parser: every line, less the Markdown for headings and links. A
    /// list, a quote or anything else the app would not show as written keeps
    /// its marks among the words and fails the comparison.
    @Test func showsAllOfTheDocument() throws {
        let policy = try PrivacyPolicy.bundled()
        let url = try #require(Bundle.main.url(forResource: "PRIVACY", withExtension: "md"))
        let markdown = try String(contentsOf: url, encoding: .utf8)

        let shown = ([policy.title] + policy.blocks.map { String($0.text.characters) })
            .joined(separator: "\n")
        let written = markdown
            .replacing(#/^#+ /#.anchorsMatchLineEndings(), with: "")
            .replacing(#/\[([^\]]*)\]\([^)]*\)/#) { $0.output.1 }
        #expect(Self.words(shown) == Self.words(written))
    }

    private static func words(_ text: String) -> [Substring] {
        text.split(whereSeparator: \.isWhitespace)
    }
}
