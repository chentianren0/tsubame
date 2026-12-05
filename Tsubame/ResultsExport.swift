import CoreTransferable
import Foundation
import SwiftData
import TsubameEngine
import UniformTypeIdentifiers

/// The JSON file that History exports (spec 3.5). The debug build's sample
/// results are a file in the same form.
///
/// It holds a version number and the results, oldest first. Each result is the
/// kind of connection, when there was one, and the engine's result in its own
/// `Codable` form, with dates in ISO 8601. A number that was measured but has
/// no value has no `value` key; a number that was not measured is not there.
nonisolated struct ResultsExport: Codable {
    /// The version of the file's form. Raise it whenever the form changes,
    /// including through a change to the engine's result type.
    static let currentVersion = 1

    var version: Int
    var results: [Entry]

    struct Entry: Codable {
        var connection: ConnectionKind?
        var test: TestResult
    }

    @MainActor
    init(_ results: some Sequence<StoredResult>) {
        version = Self.currentVersion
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
            // The format cuts a date to the millisecond. Half a millisecond
            // added first makes it the nearest one, so that a date read from
            // this form, such as .505, is not written back as .504.
            try container.encode((date + 0.0005).formatted(Self.dateFormat))
        }
        return try encoder.encode(self)
    }

    /// ISO 8601, to the millisecond.
    private static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
}

/// Every result kept, as the file that History exports: what the share sheet
/// and the save panel are given. The file is made only when it is shared or
/// saved, because making it reads every result with its readings, which
/// History's list never does.
nonisolated struct ResultsFile: Transferable {
    let store: ModelContainer

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            try await file.contents()
        }
        .suggestedFileName { _ in "\(name).json" }
    }

    @MainActor private func contents() throws -> Data {
        try ResultsExport(store.mainContext.fetch(FetchDescriptor<StoredResult>())).json()
    }

    /// The file's name, without its extension, with the day of the export,
    /// such as "Tsubame Results 2026-12-04".
    static var name: String {
        let day = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return String(localized: "Tsubame Results \(day)", comment: "The name of the file of exported results, without its extension. The placeholder is the day of the export, such as 2026-12-04.")
    }
}

#if DEBUG
extension ResultsExport {
    /// Results for judging History and the result page without running a
    /// test (spec 4), from a file that the release build leaves out.
    ///
    /// Together they hold both tests with every number of each, thousands of
    /// timing readings, a number with no value, each level of confidence that
    /// occurs, each kind of server, a server whose certificate is not checked,
    /// a classic result from a server in Apple's format, and each kind of
    /// connection and none.
    static func samples() throws -> ResultsExport {
        guard let url = Bundle.main.url(forResource: "SampleResults", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            try dateFormat.parse(decoder.singleValueContainer().decode(String.self))
        }
        return try decoder.decode(ResultsExport.self, from: Data(contentsOf: url))
    }
}
#endif
