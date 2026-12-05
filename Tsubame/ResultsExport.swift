import CoreTransferable
import Foundation
import SwiftData
import TsubameEngine
import UniformTypeIdentifiers

/// The JSON file that History exports (spec 3.5). The debug build's sample
/// results are a file in the same form.
///
/// It holds a version number, the results, and the failed tests, each oldest
/// first, with dates in ISO 8601.
/// - A result is the kind of connection, when there was one, and the engine's
///   result in its own `Codable` form. A number that was measured but has no
///   value has no `value` key; a number that was not measured is not there.
/// - A failed test (since version 2) is the kind of connection, when there was
///   one, when it started, how long it ran in seconds, why it failed (the name
///   of the engine's `TestFailure`) and the server, in the engine's form. The
///   failed tests are apart from the results, so that every entry of
///   `results` is a result, as in version 1: a reader of version 1 that reads
///   only `results` misreads nothing, and learns of the failed tests from the
///   version.
nonisolated struct ResultsExport: Codable {
    /// The version of the file's form. Raise it whenever the form changes,
    /// including through a change to the engine's result type.
    static let currentVersion = 2

    var version: Int
    var results: [Entry]
    var failedTests: [FailedTest]

    struct Entry: Codable {
        var connection: ConnectionKind?
        var test: TestResult
    }

    struct FailedTest: Codable, Equatable {
        var connection: ConnectionKind?
        var date: Date
        var duration: TimeInterval
        var reason: TestFailure
        var server: Server

        @MainActor
        init(_ failure: StoredFailure) {
            connection = failure.connection
            date = failure.date
            duration = failure.duration
            reason = failure.reason
            server = failure.server
        }
    }

    @MainActor
    init(results: some Sequence<StoredResult>, failedTests: some Sequence<StoredFailure>) {
        version = Self.currentVersion
        self.results = results
            .sorted { $0.date < $1.date }
            .map { Entry(connection: $0.connection, test: $0.result) }
        self.failedTests = failedTests
            .sorted { $0.date < $1.date }
            .map(FailedTest.init)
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

/// Every test kept, as the file that History exports: what the share sheet
/// and the save panel are given. It holds the failed tests also while History
/// hides them: the file is the whole record. It is made only when it is
/// shared or saved, because making it reads every result with its readings,
/// which History's list never does.
nonisolated struct ResultsFile: Transferable {
    let store: ModelContainer

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { file in
            try await file.contents()
        }
        .suggestedFileName { _ in "\(name).json" }
    }

    @MainActor private func contents() throws -> Data {
        let store = store.mainContext
        return try ResultsExport(results: store.fetch(FetchDescriptor<StoredResult>()), failedTests: store.fetch(FetchDescriptor<StoredFailure>())).json()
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
    /// connection and none. Among them are failed tests, each kind of failure
    /// once, each between results.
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
