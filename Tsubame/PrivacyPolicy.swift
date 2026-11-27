import Foundation

/// The privacy policy as the app shows it.
///
/// Its one source is the document in the repository, `docs/privacy`, which
/// the app bundles: one Markdown file for each language the app is translated
/// into, named after the language's `.lproj` folder (`en.md`, `fr.md`,
/// `zh-Hans.md`).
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
        /// The app bundles no document for this language.
        case missingDocument(language: String)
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

    /// The policy in a language, from the copy of the document in the bundle.
    init(language: String, bundle: Bundle = .main) throws {
        guard let url = bundle.url(forResource: language, withExtension: "md") else {
            throw Error.missingDocument(language: language)
        }
        try self.init(markdown: String(contentsOf: url, encoding: .utf8))
    }

    /// The policy in the language the app's interface is shown in.
    static func inInterfaceLanguage(bundle: Bundle = .main) throws -> PrivacyPolicy {
        try PrivacyPolicy(language: bundle.preferredLocalizations.first ?? "en", bundle: bundle)
    }
}
