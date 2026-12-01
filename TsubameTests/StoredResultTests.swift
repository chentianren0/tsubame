import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// A result kept in History comes back from the store as it went in.
@MainActor
struct StoredResultTests {
    @Test func resultIsReadBackAsItWasWritten() throws {
        // A store in a file, written by one container and read by another,
        // so that the results really go through the store. The samples hold
        // every number of both tests, thousands of readings, a number with no
        // value, each kind of server and each kind of connection and none.
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let configuration = ModelConfiguration(url: directory.appending(path: "Test.store"), cloudKitDatabase: .none)
        let samples = try ResultsExport.samples().results.sorted { $0.test.date > $1.test.date }

        let writer = try ModelContainer(for: StoredResult.self, configurations: configuration)
        for sample in samples {
            writer.mainContext.insert(StoredResult(sample.test, connection: sample.connection))
        }
        try writer.mainContext.save()

        // Read as History reads them: the list first, which leaves each
        // result out, then the result, when it is opened.
        let reader = try ModelContainer(for: StoredResult.self, configurations: configuration)
        let stored = try reader.mainContext.fetch(FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        #expect(stored.map(\.result) == samples.map(\.test))
        #expect(stored.map(\.connection) == samples.map(\.connection))
    }
}
