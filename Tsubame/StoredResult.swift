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
nonisolated enum ConnectionKind: String, Codable, CaseIterable {
    case wifi
    case mobile
    case wired
}

extension ModelContainer {
    /// The app's one store, on the device only (spec 4).
    ///
    /// Every piece of the app that keeps data adds its models to this schema.
    static var schema: Schema {
        Schema([StoredResult.self])
    }

    /// Opens the app's store.
    ///
    /// - Parameter inMemory: Whether the store lives in memory only, and is
    ///   gone when the app quits.
    static func app(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: configuration)
    }
}

extension ModelContext {
    /// Keeps a result in History.
    func saveResult(_ result: TestResult, connection: ConnectionKind) throws {
        insert(StoredResult(result, connection: connection))
        try savingOrRollingBack()
    }

    /// Deletes the given results from History.
    func deleteResults(_ results: some Sequence<StoredResult>) throws {
        for result in results {
            delete(result)
        }
        try savingOrRollingBack()
    }

    /// Deletes every result in History.
    func deleteAllResults() throws {
        try deleteResults(fetch(FetchDescriptor<StoredResult>()))
    }

    /// Saves the changes, or discards them if they cannot be saved, so that
    /// what the app shows stays what the store holds.
    private func savingOrRollingBack() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
