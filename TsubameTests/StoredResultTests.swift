import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// A test kept in History comes back from the store as it went in: a result,
/// and a failed test.
@MainActor
struct StoredResultTests {
    @Test func testsAreReadBackAsTheyWereWritten() throws {
        // A store in a file, written by one container and read by another,
        // so that the tests really go through the store. The samples hold
        // every number of both tests, thousands of readings, a number with no
        // value, each kind of server and each kind of connection and none,
        // and the failures a test can meet.
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let configuration = ModelConfiguration(url: directory.appending(path: "Test.store"), cloudKitDatabase: .none)
        let samples = try ResultsExport.samples()

        let writer = try ModelContainer(for: .app, configurations: configuration)
        for sample in samples.results {
            writer.mainContext.insert(StoredResult(sample.test, connection: sample.connection))
        }
        for failed in samples.failedTests {
            writer.mainContext.insert(StoredFailure(failed))
        }
        try writer.mainContext.save()

        // Read as History reads them: the list first, which leaves each
        // result out, then the result, when it is opened.
        let reader = try ModelContainer(for: .app, configurations: configuration)
        let results = try reader.mainContext.fetch(FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date)]))
        let byDate = samples.results.sorted { $0.test.date < $1.test.date }
        #expect(results.map(\.result) == byDate.map(\.test))
        #expect(results.map(\.connection) == byDate.map(\.connection))
        let failures = try reader.mainContext.fetch(FetchDescriptor<StoredFailure>(sortBy: [SortDescriptor(\.date)]))
        #expect(failures.map(ResultsExport.FailedTest.init) == samples.failedTests.sorted { $0.date < $1.date })
    }
}
