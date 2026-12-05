import Foundation
import SwiftData
import TsubameEngine

/// A result kept in History (spec 3.5): what the engine measured, and the kind
/// of connection the test ran on, which the engine does not know.
///
/// The store keeps `result` and `server` in the engine's own `Codable` form,
/// and reads them back with the engine's types of the day. Once the app has
/// shipped, results already stored must keep decoding:
/// - Safe: a new optional property in the engine's types, a new case of an
///   enum, and a new property of this model that is optional or has a default.
/// - Breaks stored results: a new property that is not optional, a property,
///   case or associated-value label renamed or removed, a type changed. A
///   result that no longer decodes cannot be shown or exported; a server that
///   no longer decodes breaks History's list. `StoredServer` keeps `Server` in
///   the same form, and the Test screen reads every stored server, so a
///   stored server that no longer decodes stops the app at every launch.
/// `SampleResults.json` is the guard: the store test decodes it, and it holds
/// each kind of server, so keep the file of the shipped version as it is.
@Model
final class StoredResult {
    // What History's list shows, copied from the result into properties of
    // their own, so that the list reads neither the result nor its readings.

    /// When the test started. History sorts by it.
    private(set) var date: Date
    /// The server the test ran against.
    @Attribute(.codable) private(set) var server: Server
    /// The download speed, in megabits per second, or nil when it has no value.
    private(set) var downloadSpeed: Double?
    /// The upload speed, in megabits per second, or nil when it has no value.
    private(set) var uploadSpeed: Double?

    /// The kind of connection the test ran on, or nil when it was none of
    /// Wi-Fi, mobile or wired.
    private(set) var connection: ConnectionKind?

    /// What the test measured, in a model of its own. History's query
    /// fetches every column of this model, and a related model is read only
    /// when it is used, so the list never reads a result's readings.
    @Relationship(deleteRule: .cascade) private var measured: StoredTestResult

    init(_ result: TestResult, connection: ConnectionKind?) {
        date = result.date
        server = result.server
        downloadSpeed = result.metrics[.downloadSpeed]?.value
        uploadSpeed = result.metrics[.uploadSpeed]?.value
        self.connection = connection
        measured = StoredTestResult(result)
    }

    /// What the test measured, with its own copy of the server's details, so
    /// that editing or deleting a server does not change it. It can hold
    /// thousands of readings.
    var result: TestResult {
        measured.result
    }
}

extension ModelContext {
    /// Deletes a result kept in History for good, with what it measured. If
    /// it cannot be deleted, it stays.
    func deleteResult(_ result: StoredResult) throws {
        delete(result)
        try saveOrRollBack()
    }

    /// Deletes these results for good, with what they measured: the ones that
    /// Delete All counted. A result kept since stays. If they cannot be
    /// deleted, they stay.
    func deleteResults(_ counted: Set<PersistentIdentifier>) throws {
        // Each one is deleted, as one result is, so that its readings go
        // with it.
        for result in try fetch(FetchDescriptor<StoredResult>()) where counted.contains(result.persistentModelID) {
            delete(result)
        }
        try saveOrRollBack()
    }

    private func saveOrRollBack() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}

/// The engine's result of a test kept in History, in its own `Codable` form,
/// as JSON. Only its `StoredResult` refers to it.
@Model
final class StoredTestResult {
    @Attribute(.codable) private(set) var result: TestResult

    init(_ result: TestResult) {
        self.result = result
    }
}

/// The kind of connection a test ran on (spec 3.5).
nonisolated enum ConnectionKind: String, Codable {
    case wifi
    case mobile
    case wired
}
