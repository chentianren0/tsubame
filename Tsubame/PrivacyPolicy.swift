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

    enum Error: Swift.Error {
        /// The app does not bundle the document.
        case missingDocument
        /// The document does not start with a level-one heading.
        case missingTitle
        /// The document holds a kind of block the app does not show, such as a
        /// list or a quote, so the app would not show what the document says.
        case unsupportedBlock(String)
    }

    /// The document's level-one heading, which the app shows as the page's title.
    let title: String
    /// Everything after the title, in order.
    let blocks: [Block]

    /// Reads a document made of a level-one heading for the title, followed by
    /// headings and paragraphs.
    init(markdown: String) throws {
        let document = try AttributedString(markdown: markdown, options: .init(interpretedSyntax: .full))
        var title: String?
        var blocks: [Block] = []
        for (intent, range) in document.runs[\.presentationIntent] {
            let text = AttributedString(document[range])
            // A block nested in another, such as a paragraph in a list item,
            // has more than one component.
            guard let components = intent?.components, components.count == 1 else {
                throw Error.unsupportedBlock(String(text.characters))
            }
            switch components[0].kind {
            case .header(level: 1) where title == nil && blocks.isEmpty:
                title = String(text.characters)
            case .header where title != nil:
                blocks.append(Block(id: blocks.count, kind: .heading, text: text))
            case .paragraph where title != nil:
                blocks.append(Block(id: blocks.count, kind: .paragraph, text: text))
            case .header, .paragraph:
                throw Error.missingTitle
            default:
                throw Error.unsupportedBlock(String(text.characters))
            }
        }
        guard let title else { throw Error.missingTitle }
        self.title = title
        self.blocks = blocks
    }

    /// The copy of the document the app bundles.
    static var documentURL: URL? {
        Bundle.main.url(forResource: "PRIVACY", withExtension: "md")
    }

    /// The policy, from the copy of the document in the app.
    static func bundled() throws -> PrivacyPolicy {
        guard let url = documentURL else { throw Error.missingDocument }
        return try PrivacyPolicy(markdown: String(contentsOf: url, encoding: .utf8))
    }
}
