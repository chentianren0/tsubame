import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// Deleting results in History (issue 71): what goes is what the user
/// deleted, with its readings, and nothing else. Neither mistake shows on the
/// screen: another result gone among many looks like the rest, and readings
/// left behind stay on the device after the user deleted them, as the privacy
/// policy says they can.
///
/// The results go through a store in a file: written by one container,
/// deleted through a second as History deletes them, and read back by a
/// third.
@MainActor
struct DeletingResultsTests {
    /// The sample results, newest first, as History lists them.
    let samples = try! ResultsExport.samples().results.sorted { $0.test.date > $1.test.date }

    @Test func deletingAResultDeletesItWithItsReadingsAndNoOther() throws {
        let store = try SampleFileStore(samples)
        defer { store.remove() }

        // The third result of the list: one with results on both sides.
        let history = try store.container()
        let listed = try history.mainContext.fetch(Self.newestFirst)
        try history.mainContext.deleteResult(listed[2])

        let reader = try store.container()
        var expected = samples
        expected.remove(at: 2)
        #expect(try reader.mainContext.fetch(Self.newestFirst).map(\.result) == expected.map(\.test))
        #expect(try reader.mainContext.fetchCount(FetchDescriptor<StoredTestResult>()) == expected.count)
    }

    /// Delete All deletes the results its question counted, with their
    /// readings: a test that ends while the question is open keeps its
    /// result, which the question did not count.
    @Test func deleteAllTakesWhatItCountedWithTheirReadings() throws {
        let store = try SampleFileStore(samples)
        defer { store.remove() }

        let history = try store.container()
        let counted = Set(try history.mainContext.fetchIdentifiers(FetchDescriptor<StoredResult>()))
        let late = samples[0]
        history.mainContext.insert(StoredResult(late.test, connection: late.connection))
        try history.mainContext.save()
        try history.mainContext.deleteResults(counted)

        let reader = try store.container()
        #expect(counted.count == samples.count)
        #expect(try reader.mainContext.fetch(Self.newestFirst).map(\.result) == [late.test])
        #expect(try reader.mainContext.fetchCount(FetchDescriptor<StoredTestResult>()) == 1)
    }

    private static let newestFirst = FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date, order: .reverse)])
}

/// A store in a file of its own that holds results, for containers that each
/// open it afresh.
@MainActor
private struct SampleFileStore {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    init(_ results: [ResultsExport.Entry]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let writer = try container()
        for result in results {
            writer.mainContext.insert(StoredResult(result.test, connection: result.connection))
        }
        try writer.mainContext.save()
    }

    func container() throws -> ModelContainer {
        try ModelContainer(for: StoredResult.self, configurations: ModelConfiguration(url: directory.appending(path: "Test.store"), cloudKitDatabase: .none))
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}
