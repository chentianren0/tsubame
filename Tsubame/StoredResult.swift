import Foundation
import SwiftData
import TsubameEngine

/// A result kept in History (spec 3.5): what the engine measured, and the kind
/// of connection the test ran on, which the engine does not know.
@Model
final class StoredResult {
    // What History's list shows, copied from the result into properties of
    // their own, so that the list reads them without decoding each result.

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

    /// What the test measured, with its own copy of the server's details, so
    /// that editing or deleting a server does not change it. It can hold
    /// thousands of readings.
    ///
    /// It is stored in the engine's own `Codable` form, as JSON.
    @Attribute(.codable) private(set) var result: TestResult

    init(_ result: TestResult, connection: ConnectionKind?) {
        date = result.date
        server = result.server
        downloadSpeed = result.metrics[.downloadSpeed]?.value
        uploadSpeed = result.metrics[.uploadSpeed]?.value
        self.connection = connection
        self.result = result
    }
}

/// The kind of connection a test ran on (spec 3.5).
nonisolated enum ConnectionKind: String, Codable {
    case wifi
    case mobile
    case wired
}

extension StoredResult {
    /// History's list, newest first. It fetches only what the list shows, so
    /// that a result's readings are read and decoded only when its page opens.
    static var list: FetchDescriptor<StoredResult> {
        var descriptor = FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.propertiesToFetch = [\.date, \.server, \.downloadSpeed, \.uploadSpeed, \.connection]
        return descriptor
    }
}

extension ModelContext {
    /// Deletes results from History. If the deletion cannot be saved, it is
    /// discarded, so that what the app shows stays what the store holds.
    func deleteResults(_ results: some Sequence<StoredResult>) throws {
        for result in results {
            delete(result)
        }
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
