import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// An update over the store of an earlier version (issue 90): the results that
/// 1.1.1 kept on the owner's devices still open after the update, with their
/// readings, and so do the servers the user added. Neither mistake shows until
/// it hurts: a result whose readings no longer decode looks the same in the
/// list until it is opened or exported, and a stored server that no longer
/// decodes stops the app at every launch.
///
/// `ShippedStore.store` was written by the store of 1.1.1, `main` at c2a51c1,
/// whose models are those of v1.1.1-beta.2: the sample results 3 to 6, which
/// hold the classic test against four kinds of server, a number without a
/// value, each kind of connection and none; and two servers, the sample
/// server in Apple's format whose certificate is not checked, and the
/// LibreSpeed one. Keep it as it is: it stands for the stores on the devices.
@MainActor
struct StoreUpdateTests {
    @Test func theShippedStoreOpensWithItsResultsReadingsAndServers() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        // A copy: the update writes to the store.
        let shipped = try #require(Bundle(for: BundleToken.self).url(forResource: "ShippedStore", withExtension: "store"))
        let url = directory.appending(path: "default.store")
        try FileManager.default.copyItem(at: shipped, to: url)
        let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
        let samples = try ResultsExport.samples().results

        let updated = try ModelContainer(for: .app, configurations: configuration)
        let newestFirst = FetchDescriptor<StoredResult>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        let results = try updated.mainContext.fetch(newestFirst)
        #expect(results.map(\.result) == samples[2...5].map(\.test))
        #expect(results.map(\.connection) == samples[2...5].map(\.connection))
        // What History's rows read, from columns of their own.
        #expect(results.map(\.downloadSpeed) == samples[2...5].map { $0.test.metrics[.downloadSpeed]?.value })
        #expect(results.map(\.uploadSpeed) == samples[2...5].map { $0.test.metrics[.uploadSpeed]?.value })
        let servers = try updated.mainContext.fetch(FetchDescriptor<StoredServer>())
        #expect(Set(servers.map(\.server)) == [samples[1].test.server, samples[3].test.server])

        // The updated store keeps a failed test beside them, and a later
        // launch reads both.
        updated.mainContext.insert(StoredFailure(.unreachable, server: .apple, date: .now, duration: 10, connection: .wifi))
        try updated.mainContext.save()
        let relaunched = try ModelContainer(for: .app, configurations: configuration)
        #expect(try relaunched.mainContext.fetch(newestFirst).map(\.result) == samples[2...5].map(\.test))
        #expect(try relaunched.mainContext.fetch(FetchDescriptor<StoredFailure>()).map(\.reason) == [.unreachable])
    }
}

/// A class of the test bundle, which finds the bundle's files.
private final class BundleToken {}
