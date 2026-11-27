import Foundation
import SwiftData
import TsubameEngine

/// A result kept in History (spec 3.5): what the engine measured, and the kind
/// of connection the test ran on, which the engine does not know.
@Model
final class StoredResult {
    /// When the test started. It is the result's own date, kept as a property
    /// of its own so that History can sort by it.
    private(set) var date: Date

    /// The kind of connection the test ran on.
    private(set) var connection: ConnectionKind

    /// What the test measured, with its own copy of the server's details, so
    /// that editing or deleting a server does not change it.
    ///
    /// It is stored in the engine's own `Codable` form, as JSON.
    @Attribute(.codable) private(set) var result: TestResult

    init(_ result: TestResult, connection: ConnectionKind) {
        date = result.date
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
