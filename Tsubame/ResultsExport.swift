import CoreTransferable
import Foundation
import TsubameEngine
import UniformTypeIdentifiers

/// The JSON file that History exports (spec 3.5).
///
/// It holds a version number and the results, oldest first. Each result is the
/// kind of connection and the engine's result in its own `Codable` form, with
/// dates in ISO 8601. A number that was measured but has no value has no
/// `value` key; a number that was not measured is not there.
nonisolated struct ResultsExport: Encodable {
    /// The version of the file's form. Raise it whenever the form changes,
    /// including through a change to the engine's result type.
    static let currentVersion = 1

    let version = currentVersion
    let results: [Entry]

    struct Entry: Encodable {
        let connection: ConnectionKind
        let test: TestResult
    }

    @MainActor
    init(_ results: some Sequence<StoredResult>) {
        self.results = results
            .sorted { $0.date < $1.date }
            .map { Entry(connection: $0.connection, test: $0.result) }
    }

    /// The file's contents.
    func json() throws -> Data {
        let encoder = JSONEncoder()
        // Sorted keys keep the file the same from one export to the next.
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        }
        return try encoder.encode(self)
    }
}

/// An exported file, as the file exporter writes it.
nonisolated struct ResultsFile: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            file.data
        }
    }
}
