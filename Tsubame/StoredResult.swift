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
///   enum, a new property of this model that is optional or has a default,
///   and a new model, as `StoredFailure` was after 1.1.1.
/// - Breaks stored results: a new property that is not optional, a property,
///   case or associated-value label renamed or removed, a type changed. A
///   result that no longer decodes cannot be shown or exported; a server that
///   no longer decodes breaks History's list. `StoredServer` keeps `Server` in
///   the same form, and the Test screen reads every stored server, so a
///   stored server that no longer decodes stops the app at every launch.
/// `SampleResults.json` is the guard: the store test decodes it, and it holds
/// each kind of server, so keep its results as they are. `ShippedStore.store`
/// is the other: a store written by 1.1.1, which the update test opens.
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

/// The engine's result of a test kept in History, in its own `Codable` form,
/// as JSON. Only its `StoredResult` refers to it.
@Model
final class StoredTestResult {
    @Attribute(.codable) private(set) var result: TestResult

    init(_ result: TestResult) {
        self.result = result
    }
}

/// A failed test kept in History (spec 3.5, issue 90): when it started, the
/// server with its own copy of the details, the kind of connection, why it
/// failed and how long it ran. It has no numbers: the engine ends a failed
/// test with its reason and no result. A stopped test keeps nothing.
///
/// It is a model of its own beside `StoredResult`, not a result without
/// numbers, so that nothing that reads a result has to ask whether it is one;
/// History lists the two by the time of the test (`KeptTest`). It keeps
/// `server` and `reason` in the engine's own `Codable` form, by the rules
/// that `StoredResult` gives.
@Model
final class StoredFailure {
    /// When the test started. History sorts by it, among the results.
    private(set) var date: Date
    /// The server the test ran against.
    @Attribute(.codable) private(set) var server: Server
    /// The kind of connection the test ran on, or nil when it was none of
    /// Wi-Fi, mobile or wired.
    private(set) var connection: ConnectionKind?
    /// Why the test failed.
    private(set) var reason: TestFailure
    /// From the start of the test to its failure, in seconds.
    private(set) var duration: TimeInterval

    init(_ reason: TestFailure, server: Server, date: Date, duration: TimeInterval, connection: ConnectionKind?) {
        self.date = date
        self.server = server
        self.connection = connection
        self.reason = reason
        self.duration = duration
    }

    /// The user default that remembers whether History shows the failed
    /// tests: History's menu item Show Failed Tests, on until the user turns
    /// it off.
    static let shownKey = "showsFailedTests"
}

/// A test kept in History: its result, or why it failed. History lists both
/// kinds by the time of the test.
enum KeptTest: Identifiable {
    case result(StoredResult)
    case failure(StoredFailure)

    var id: PersistentIdentifier {
        switch self {
        case .result(let result): result.persistentModelID
        case .failure(let failure): failure.persistentModelID
        }
    }

    /// When the test started.
    var date: Date {
        switch self {
        case .result(let result): result.date
        case .failure(let failure): failure.date
        }
    }
}

extension ModelContext {
    /// Deletes a test kept in History for good: a result with what it
    /// measured, or a failed test. If it cannot be deleted, it stays.
    func deleteTest(_ test: KeptTest) throws {
        switch test {
        case .result(let result): delete(result)
        case .failure(let failure): delete(failure)
        }
        try saveOrRollBack()
    }

    /// Deletes these tests for good, the results with what they measured: the
    /// ones that Delete All counted. A test kept since stays. If they cannot
    /// be deleted, they stay.
    func deleteTests(_ counted: Set<PersistentIdentifier>) throws {
        // Each one is deleted, as one test is, so that a result's readings go
        // with it.
        for result in try fetch(FetchDescriptor<StoredResult>()) where counted.contains(result.persistentModelID) {
            delete(result)
        }
        for failure in try fetch(FetchDescriptor<StoredFailure>()) where counted.contains(failure.persistentModelID) {
            delete(failure)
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

/// The kind of connection a test ran on (spec 3.5).
nonisolated enum ConnectionKind: String, Codable {
    case wifi
    case mobile
    case wired
}
