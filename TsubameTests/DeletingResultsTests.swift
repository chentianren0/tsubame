import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// Deleting tests in History (issues 71 and 90): what goes is what the user
/// deleted, a result with its readings, and nothing else. Neither mistake
/// shows on the screen: another test gone among many looks like the rest, and
/// readings left behind stay on the device after the user deleted them, as
/// the privacy policy says they can. Nor would a failed test that Delete All
/// left behind while History hides the failed tests.
///
/// The tests go through a store in a file: written by one container, deleted
/// through a second as History deletes them, and read back by a third.
@MainActor
struct DeletingResultsTests {
    /// The sample results and failed tests.
    let samples = try! ResultsExport.samples()

    @Test func deletingAResultDeletesItWithItsReadingsAndNoOther() throws {
        let store = try SampleFileStore(samples)
        defer { store.remove() }

        // The third result of the list: one with results on both sides.
        let history = try store.container()
        let listed = try history.mainContext.fetch(Self.newestResultsFirst)
        try history.mainContext.deleteTest(.result(listed[2]))

        let reader = try store.container()
        var expected = newestResultsFirst
        expected.remove(at: 2)
        #expect(try reader.mainContext.fetch(Self.newestResultsFirst).map(\.result) == expected.map(\.test))
        #expect(try reader.mainContext.fetchCount(FetchDescriptor<StoredTestResult>()) == expected.count)
        #expect(try reader.mainContext.fetchCount(FetchDescriptor<StoredFailure>()) == samples.failedTests.count)
    }

    @Test func deletingAFailedTestDeletesItAndNoOther() throws {
        let store = try SampleFileStore(samples)
        defer { store.remove() }

        // The second failed test, by date: one between two others.
        let history = try store.container()
        let listed = try history.mainContext.fetch(Self.oldestFailuresFirst)
        try history.mainContext.deleteTest(.failure(listed[1]))

        let reader = try store.container()
        var expected = samples.failedTests.sorted { $0.date < $1.date }
        expected.remove(at: 1)
        #expect(try reader.mainContext.fetch(Self.oldestFailuresFirst).map(ResultsExport.FailedTest.init) == expected)
        #expect(try reader.mainContext.fetch(Self.newestResultsFirst).map(\.result) == newestResultsFirst.map(\.test))
    }

    /// Delete All deletes the tests its question counted, results with their
    /// readings and failed tests: a test that ends while the question is open
    /// keeps what it ended with, which the question did not count.
    @Test func deleteAllTakesWhatItCountedWithTheirReadings() throws {
        let store = try SampleFileStore(samples)
        defer { store.remove() }

        let history = try store.container()
        let counted = try Set(history.mainContext.fetchIdentifiers(FetchDescriptor<StoredResult>()))
            .union(history.mainContext.fetchIdentifiers(FetchDescriptor<StoredFailure>()))
        let lateResult = samples.results[0]
        let lateFailure = samples.failedTests[0]
        history.mainContext.insert(StoredResult(lateResult.test, connection: lateResult.connection))
        history.mainContext.insert(StoredFailure(lateFailure))
        try history.mainContext.save()
        try history.mainContext.deleteTests(counted)

        let reader = try store.container()
        #expect(counted.count == samples.results.count + samples.failedTests.count)
        #expect(try reader.mainContext.fetch(Self.newestResultsFirst).map(\.result) == [lateResult.test])
        #expect(try reader.mainContext.fetchCount(FetchDescriptor<StoredTestResult>()) == 1)
        #expect(try reader.mainContext.fetch(Self.oldestFailuresFirst).map(ResultsExport.FailedTest.init) == [lateFailure])
    }

    /// The sample results, newest first, as History lists them.
    private var newestResultsFirst: [ResultsExport.Entry] {
        samples.results.sorted { $0.test.date > $1.test.date }
    }

    private static let newestResultsFirst = FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date, order: .reverse)])
    private static let oldestFailuresFirst = FetchDescriptor<StoredFailure>(sortBy: [SortDescriptor(\.date)])
}

/// A store in a file of its own that holds results and failed tests, for
/// containers that each open it afresh.
@MainActor
private struct SampleFileStore {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    init(_ samples: ResultsExport) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let writer = try container()
        for result in samples.results {
            writer.mainContext.insert(StoredResult(result.test, connection: result.connection))
        }
        for failed in samples.failedTests {
            writer.mainContext.insert(StoredFailure(failed))
        }
        try writer.mainContext.save()
    }

    func container() throws -> ModelContainer {
        try ModelContainer(for: .app, configurations: ModelConfiguration(url: directory.appending(path: "Test.store"), cloudKitDatabase: .none))
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}
