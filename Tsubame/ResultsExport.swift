import CoreTransferable
import Foundation
import SwiftData
import TsubameEngine
import UniformTypeIdentifiers

/// The JSON file that History exports (spec 3.5). The debug build's sample
/// results are a file in the same form.
///
/// It holds a version number, the results, and the failed tests, each oldest
/// first, with dates in ISO 8601, written without spaces or line breaks and
/// with the keys sorted.
/// - A result is the kind of connection, when there was one, and the engine's
///   result in its own `Codable` form. A number that was measured but has no
///   value has no `value` key; a number that was not measured is not there.
/// - A failed test is the kind of connection, when there was one, when it
///   started, how long it ran in seconds, why it failed (the name of the
///   engine's `TestFailure`) and the server, in the engine's form.
/// The two kinds have shapes of their own, so each has a list of its own, and
/// no entry needs a mark to say which kind it is.
nonisolated struct ResultsExport: Decodable {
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

        init(_ failure: StoredFailure) {
            connection = failure.connection
            date = failure.date
            duration = failure.duration
            reason = failure.reason
            server = failure.server
        }
    }

    /// Writes every test kept in the store to a file in this form.
    ///
    /// The results are read a batch at a time, each batch in a context of its
    /// own that lets go of their readings, and each is written as it is read:
    /// a result of Apple's test holds thousands of readings, and neither the
    /// file nor every result's readings are held at once. A cancelled task
    /// stops between batches.
    static func write(_ store: ModelContainer, to url: URL) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        let encoder = encoder
        var isFirst = true
        func append(_ text: String) throws {
            try file.write(contentsOf: Data(text.utf8))
        }
        func append(entry: some Encodable) throws {
            if !isFirst {
                try append(",")
            }
            try file.write(contentsOf: encoder.encode(entry))
            isFirst = false
        }

        // The keys in the order that sorting gives them.
        try append(#"{"failedTests":["#)
        for failure in try ModelContext(store).fetch(FetchDescriptor<StoredFailure>(sortBy: [SortDescriptor(\.date)])) {
            try append(entry: FailedTest(failure))
        }
        try append(#"],"results":["#)
        isFirst = true
        var oldestFirst = FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date)])
        // A new context has no unsaved changes, but sorted identifiers are
        // fetched only when it is told not to look for them.
        oldestFirst.includePendingChanges = false
        let identifiers = try ModelContext(store).fetchIdentifiers(oldestFirst)
        for start in stride(from: 0, to: identifiers.count, by: resultsPerBatch) {
            try Task.checkCancellation()
            let batch = Array(identifiers[start..<min(start + resultsPerBatch, identifiers.count)])
            var descriptor = FetchDescriptor<StoredResult>(predicate: #Predicate { batch.contains($0.persistentModelID) }, sortBy: [SortDescriptor(\.date)])
            // The readings come in the same fetch: read later, those of a
            // result deleted meanwhile, in History or by Clear History, would
            // no longer be there, and SwiftData stops the app. A result
            // deleted before its batch is fetched is simply not in it.
            descriptor.relationshipKeyPathsForPrefetching = [\.measured]
            // The decoded readings and the encoded text of a batch are let go
            // of before the next one, so that memory stays flat.
            try autoreleasepool {
                for result in try ModelContext(store).fetch(descriptor) {
                    try append(entry: Entry(connection: result.connection, test: result.result))
                }
            }
        }
        try append(#"],"version":\#(currentVersion)}"#)
    }

    /// How many results the export reads at a time: twenty results of
    /// Apple's test are about 3 MB of JSON, and each batch is one query.
    static let resultsPerBatch = 20

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        // Sorted keys keep the file the same from one export to the next.
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            // The format cuts a date to the millisecond. Half a millisecond
            // added first makes it the nearest one, so that a date read from
            // this form, such as .505, is not written back as .504.
            try container.encode((date + 0.0005).formatted(Self.dateFormat))
        }
        return encoder
    }

    /// ISO 8601, to the millisecond.
    private static let dateFormat = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
}

/// The file that History exports, written among the temporary files before
/// the share sheet or the save panel is given it, and removed when they are
/// done with it. The share sheet asks for a file only once it has opened, and
/// keeps the window waiting until it has it, so the file is written first.
nonisolated struct ResultsFile: Transferable, Identifiable {
    let url: URL

    var id: URL {
        url
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            SentTransferredFile(file.url)
        }
    }

    /// Writes every test kept, away from the main actor. A cancelled task
    /// stops between batches of results, and leaves no file.
    @concurrent static func write(_ store: ModelContainer) async throws -> ResultsFile {
        remove()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: "\(name).json")
            try ResultsExport.write(store, to: url)
            // Cancelled during the last batch, it gives no file either.
            try Task.checkCancellation()
            return ResultsFile(url: url)
        } catch {
            remove()
            throw error
        }
    }

    /// Removes the export's file.
    static func remove() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// The export's folder among the temporary files. Each export empties it
    /// first, which also takes a file that an earlier launch left there.
    private static let folder = URL.temporaryDirectory.appending(path: "Export", directoryHint: .isDirectory)

    /// The file's name, without its extension, with the day of the export,
    /// such as "Tsubame Results 2026-12-04".
    static var name: String {
        let day = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return String(localized: "Tsubame Results \(day)", comment: "The name of the file of exported results, without its extension. The placeholder is the day of the export, such as 2026-12-04.")
    }
}

#if DEBUG
extension ResultsExport {
    /// Results for judging History and the result page without running a test,
    /// from a file that the release build leaves out.
    ///
    /// Together they hold both tests with every number of each, thousands of
    /// timing readings, a number with no value, each level of confidence that
    /// occurs, each kind of server, a server whose certificate is not checked,
    /// a classic result from a server in Apple's format, and each kind of
    /// connection and none. Between the results are failed tests, one for each
    /// reason a test can meet: the fourth, plain HTTP refused, can meet only a
    /// server that is being added.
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
