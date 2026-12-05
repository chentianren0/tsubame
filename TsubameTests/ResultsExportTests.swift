import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// The JSON file that History exports.
@MainActor
struct ResultsExportTests {
    /// The file's form, written out by hand: the results, and the failed
    /// tests in a list of their own. When this test fails because the form
    /// changed, raise the version in `ResultsExport`. Once the app has
    /// shipped, such a change may also break tests already stored, which a
    /// new version does not mend: see `StoredResult`.
    @Test func exportHasItsDocumentedForm() throws {
        let newer = StoredResult(
            TestResult(
                server: Server(.libreSpeed(address: URL(string: "http://nas.local/")!)),
                date: Date(timeIntervalSince1970: 1_795_000_000.25),
                duration: 21.5,
                bytesSent: 1000,
                bytesReceived: 2000,
                metrics: [
                    .ping: MetricResult(value: 3.5, confidence: nil, readings: [Reading(time: 0.1, value: 3.5)]),
                    .downloadSpeed: MetricResult(value: nil, confidence: .medium, readings: []),
                ]
            ),
            connection: .wired
        )
        let older = StoredResult(
            TestResult(
                server: .apple,
                date: Date(timeIntervalSince1970: 1_794_000_000),
                duration: 30,
                bytesSent: 10,
                bytesReceived: 20,
                metrics: [.idleDelay: MetricResult(value: 15.5, confidence: nil, readings: [])]
            ),
            connection: nil
        )

        let failedLater = StoredFailure(.unreachable, server: .apple, date: Date(timeIntervalSince1970: 1_794_600_000), duration: 10, connection: nil)
        let failedEarlier = StoredFailure(
            .certificateNotVerified,
            server: Server(.appleFormat(settings: URL(string: "https://192.168.1.20:4043/nq")!), skipsCertificateCheck: true),
            date: Date(timeIntervalSince1970: 1_794_500_000.5),
            duration: 0.25,
            connection: .wifi
        )

        let store = try ModelContainer(for: .app, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        for test in [newer, older] {
            store.mainContext.insert(test)
        }
        for test in [failedLater, failedEarlier] {
            store.mainContext.insert(test)
        }
        try store.mainContext.save()
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try ResultsExport.write(store, to: file)

        let exported = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary
        let expected = try JSONSerialization.jsonObject(with: Data("""
            {
              "failedTests": [
                {
                  "connection": "wifi",
                  "date": "2026-11-12T16:13:20.500Z",
                  "duration": 0.25,
                  "reason": "certificateNotVerified",
                  "server": {
                    "kind": { "appleFormat": { "settings": "https://192.168.1.20:4043/nq" } },
                    "skipsCertificateCheck": true
                  }
                },
                {
                  "date": "2026-11-13T20:00:00.000Z",
                  "duration": 10,
                  "reason": "unreachable",
                  "server": {
                    "kind": { "apple": {} },
                    "skipsCertificateCheck": false
                  }
                }
              ],
              "results": [
                {
                  "test": {
                    "bytesReceived": 20,
                    "bytesSent": 10,
                    "date": "2026-11-06T21:20:00.000Z",
                    "duration": 30,
                    "metrics": {
                      "idleDelay": { "readings": [], "value": 15.5 }
                    },
                    "server": {
                      "kind": { "apple": {} },
                      "skipsCertificateCheck": false
                    }
                  }
                },
                {
                  "connection": "wired",
                  "test": {
                    "bytesReceived": 2000,
                    "bytesSent": 1000,
                    "date": "2026-11-18T11:06:40.250Z",
                    "duration": 21.5,
                    "metrics": {
                      "downloadSpeed": { "confidence": "medium", "readings": [] },
                      "ping": { "readings": [{ "time": 0.1, "value": 3.5 }], "value": 3.5 }
                    },
                    "server": {
                      "kind": { "libreSpeed": { "address": "http://nas.local/" } },
                      "skipsCertificateCheck": false
                    }
                  }
                }
              ],
              "version": 2
            }
            """.utf8)) as? NSDictionary
        #expect(exported == expected)
    }

    /// The export reads the results a batch at a time. Across batches each
    /// result comes out once, oldest first, whatever order they were kept in.
    @Test func exportHoldsEachResultOnceOldestFirstAcrossBatches() throws {
        let store = try ModelContainer(for: .app, configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let count = ResultsExport.resultsPerBatch * 2 + 1
        let dates = (0..<count).map { Date(timeIntervalSince1970: 1_790_000_000 + Double($0) * 3600) }
        // Kept out of date order: 0, 7, 14, … wrapping round, which visits
        // each once since 7 shares no factor with the count.
        for step in 0..<count {
            let date = dates[step * 7 % count]
            store.mainContext.insert(StoredResult(TestResult(server: .apple, date: date, duration: 30, bytesSent: 0, bytesReceived: 0, metrics: [:]), connection: nil))
        }
        try store.mainContext.save()
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try ResultsExport.write(store, to: file)

        let exported = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let results = try #require(exported["results"] as? [[String: Any]])
        let iso8601 = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let exportedDates = try results.map { entry in
            let test = try #require(entry["test"] as? [String: Any])
            return try iso8601.parse(try #require(test["date"] as? String))
        }
        #expect(exportedDates == dates)
    }
}
