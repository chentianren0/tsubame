import Foundation

/// The privacy policy as the app shows it.
///
/// Its one source is the document in the repository,
/// `docs/privacy/PRIVACY.md`, which the app bundles. The policy is in English
/// only, like the README and the licence, so the app shows it in English
/// whatever language its interface is in.
nonisolated struct PrivacyPolicy {
    /// A heading or a paragraph of the document.
    struct Block: Identifiable {
        enum Kind {
            case heading, paragraph
        }

        /// The block's place in the document.
        let id: Int
        let kind: Kind
        let text: AttributedString
    }

    /// The document's level-one heading, which the app shows as the page's title.
    let title: String
    /// Every other block of the document, in order.
    let blocks: [Block]

    init(markdown: String) throws {
        var document = try AttributedString(markdown: markdown, options: .init(interpretedSyntax: .full))
        // The app opens nothing outside itself, so an address that the parser
        // makes a link, as it does with "https://" or "www.", stays text that
        // the user can copy.
        document.link = nil
        // The document is English in every language of the app, so VoiceOver
        // reads it with an English voice.
        document.languageIdentifier = "en"
        var title = ""
        var blocks: [Block] = []
        for (intent, range) in document.runs[\.presentationIntent] {
            let text = AttributedString(document[range])
            switch intent?.components.first?.kind {
            case .header(level: 1) where title.isEmpty:
                title = String(text.characters)
            case .header:
                blocks.append(Block(id: blocks.count, kind: .heading, text: text))
            default:
                blocks.append(Block(id: blocks.count, kind: .paragraph, text: text))
            }
        }
        self.title = title
        self.blocks = blocks
    }

    /// The policy, from the copy of the document in the app.
    static func bundled() throws -> PrivacyPolicy {
        guard let url = Bundle.main.url(forResource: "PRIVACY", withExtension: "md") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try PrivacyPolicy(markdown: String(contentsOf: url, encoding: .utf8))
    }
}
