import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// The results kept in History: written and read back, deleted one at a
/// time and all at once.
@MainActor
struct StoredResultTests {
    @Test func resultIsReadBackAsItWasWritten() throws {
        // A store in a file, written by one container and read by another,
        // so that the result really goes through the store.
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let configuration = ModelConfiguration(url: directory.appending(path: "Test.store"), cloudKitDatabase: .none)
        let samples = SampleResults.all()

        let writer = try ModelContainer(for: ModelContainer.schema, configurations: configuration)
        for sample in samples {
            try writer.mainContext.saveResult(sample.result, connection: sample.connection)
        }

        let reader = try ModelContainer(for: ModelContainer.schema, configurations: configuration)
        let stored = try reader.mainContext.fetch(FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        #expect(stored.map(\.result) == samples.map(\.result))
        #expect(stored.map(\.connection) == samples.map(\.connection))
        #expect(stored.map(\.date) == samples.map(\.result.date))
    }

    @Test func deletingOneResultLeavesTheOthers() throws {
        let container = try ModelContainer.app(inMemory: true)
        try SampleResults.insert(into: container.mainContext)
        let all = try container.mainContext.fetch(FetchDescriptor<StoredResult>())
        let deleted = all[1].date

        try container.mainContext.deleteResults([all[1]])

        // A new context reads what the store holds, not what is pending.
        let left = try ModelContext(container).fetch(FetchDescriptor<StoredResult>())
        #expect(left.count == all.count - 1)
        #expect(!left.map(\.date).contains(deleted))
    }

    @Test func deletingAllResultsLeavesNone() throws {
        let container = try ModelContainer.app(inMemory: true)
        try SampleResults.insert(into: container.mainContext)

        try container.mainContext.deleteAllResults()

        #expect(try ModelContext(container).fetchCount(FetchDescriptor<StoredResult>()) == 0)
    }

    @Test func everyNumberHasOnePlaceOnTheResultPage() {
        let placed = MetricGroup.allCases.flatMap(\.metrics)
        #expect(placed.count == Metric.allCases.count)
        #expect(Set(placed) == Set(Metric.allCases))
    }

    @Test func sampleResultsHoldWhatTheScreensNeed() {
        let samples = SampleResults.all()
        let results = samples.map(\.result)
        let classic: Set<Metric> = [.downloadSpeed, .uploadSpeed, .ping, .jitter, .downloadBusyPing, .uploadBusyPing]
        let responsiveness = Set(Metric.allCases).subtracting([.ping, .jitter, .downloadBusyPing, .uploadBusyPing])

        // Both tests, each with every one of its numbers.
        #expect(results.contains { $0.server.test == .classic && Set($0.metrics.keys) == classic })
        #expect(results.contains { $0.server.test == .responsiveness && Set($0.metrics.keys) == responsiveness })
        // A number with no value, and each level of confidence.
        #expect(results.contains { $0.metrics.values.contains { $0.value == nil } })
        #expect(Set(results.flatMap { $0.metrics.values.compactMap(\.confidence) }) == [.low, .medium, .high])
        // Each kind of server, one whose certificate is not checked, and each
        // kind of connection.
        #expect(Set(results.map { String(localized: $0.server.kindName) }).count == 5)
        #expect(results.contains { $0.server.skipsCertificateCheck })
        #expect(Set(samples.map(\.connection)) == Set(ConnectionKind.allCases))
    }
}
