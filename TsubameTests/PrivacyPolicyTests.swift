import Foundation
import Testing
@testable import Tsubame

/// The privacy policy in the app is the document in the repository,
/// `docs/privacy/PRIVACY.md`, which the app bundles and shows in full.
struct PrivacyPolicyTests {
    /// Compares the text the app shows with the document's words, read without
    /// the parser: every line, less the Markdown for headings and links.
    @Test func showsAllOfTheDocument() throws {
        let policy = try PrivacyPolicy.bundled()
        let url = try #require(PrivacyPolicy.documentURL)
        let markdown = try String(contentsOf: url, encoding: .utf8)

        let shown = ([policy.title] + policy.blocks.map { String($0.text.characters) })
            .joined(separator: "\n")
        let written = markdown
            .replacing(#/^#+ /#.anchorsMatchLineEndings(), with: "")
            .replacing(#/\[([^\]]*)\]\([^)]*\)/#) { $0.output.1 }
        #expect(Self.words(shown) == Self.words(written))
    }

    @Test func readsHeadingsParagraphsAndLinks() throws {
        let policy = try PrivacyPolicy(markdown: """
            # Title

            First line
            and second line, with a [link](https://example.com).

            ## Heading

            Last paragraph.
            """)
        #expect(policy.title == "Title")
        #expect(policy.blocks.map(\.kind) == [.paragraph, .heading, .paragraph])
        #expect(policy.blocks.map(\.id) == [0, 1, 2])
        #expect(String(policy.blocks[0].text.characters) == "First line and second line, with a link.")
        let link = try #require(policy.blocks[0].text.range(of: "link"))
        #expect(policy.blocks[0].text[link].link == URL(string: "https://example.com"))
    }

    @Test func refusesADocumentWithoutTitle() {
        #expect(throws: PrivacyPolicy.Error.self) {
            try PrivacyPolicy(markdown: "A paragraph.\n\n# Title\n")
        }
    }

    /// A list would lose its bullets in the app, so the document may not hold one.
    @Test func refusesBlocksTheAppDoesNotShow() {
        for markdown in ["# Title\n\n- An item\n", "# Title\n\n> A quote\n", "# Title\n\n---\n"] {
            #expect(throws: PrivacyPolicy.Error.self) {
                try PrivacyPolicy(markdown: markdown)
            }
        }
    }

    private static func words(_ text: String) -> [Substring] {
        text.split(whereSeparator: \.isWhitespace)
    }
}
