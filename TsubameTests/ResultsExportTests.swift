import Foundation
import SwiftData
import Testing
import TsubameEngine
@testable import Tsubame

/// The JSON file that History exports.
@MainActor
struct ResultsExportTests {
    @Test func exportHoldsItsVersionAndEveryResultOldestFirst() throws {
        let container = try ModelContainer.app(inMemory: true)
        try SampleResults.insert(into: container.mainContext)
        let stored = try container.mainContext.fetch(FetchDescriptor<StoredResult>())

        let file = try decoder.decode(File.self, from: ResultsExport(stored).json())

        #expect(file.version == 1)
        let oldestFirst = stored.sorted { $0.date < $1.date }
        try #require(file.results.count == oldestFirst.count)
        for (entry, stored) in zip(file.results, oldestFirst) {
            #expect(entry.connection == stored.connection)
            // Dates are kept to the millisecond.
            #expect(abs(entry.test.date.timeIntervalSince(stored.date)) < 0.001)
            var test = entry.test
            test.date = stored.result.date
            #expect(test == stored.result)
        }
    }

    /// The file's form, written out. When this test fails because the form
    /// changed, raise `ResultsExport.currentVersion`.
    @Test func exportHasItsDocumentedForm() throws {
        let container = try ModelContainer.app(inMemory: true)
        try container.mainContext.saveResult(
            TestResult(
                server: Server(.libreSpeed(address: URL(string: "http://nas.local/")!)),
                date: Date(timeIntervalSince1970: 1_795_000_000.25),
                duration: 21.5,
                bytesSent: 1000,
                bytesReceived: 2000,
                metrics: [
                    .ping: MetricResult(value: 3.5, confidence: nil, readings: [Reading(time: 0.1, value: 3.5)]),
                    .downloadSpeed: MetricResult(value: nil, confidence: .low, readings: []),
                ]
            ),
            connection: .wired
        )
        let stored = try container.mainContext.fetch(FetchDescriptor<StoredResult>())

        let exported = try JSONSerialization.jsonObject(with: ResultsExport(stored).json()) as? NSDictionary
        let expected = try JSONSerialization.jsonObject(with: Data("""
            {
              "results": [
                {
                  "connection": "wired",
                  "test": {
                    "bytesReceived": 2000,
                    "bytesSent": 1000,
                    "date": "2026-11-18T11:06:40.250Z",
                    "duration": 21.5,
                    "metrics": {
                      "downloadSpeed": { "confidence": "low", "readings": [] },
                      "ping": { "readings": [{ "time": 0.1, "value": 3.5 }], "value": 3.5 }
                    },
                    "server": {
                      "kind": { "libreSpeed": { "address": "http://nas.local/" } },
                      "skipsCertificateCheck": false
                    }
                  }
                }
              ],
              "version": 1
            }
            """.utf8)) as? NSDictionary
        #expect(exported == expected)
    }

    @Test func exportOfNoResultsHoldsItsVersion() throws {
        let file = try decoder.decode(File.self, from: ResultsExport([]).json())
        #expect(file.version == 1)
        #expect(file.results.isEmpty)
    }

    /// The exported file, as a reader would decode it.
    private struct File: Decodable {
        let version: Int
        let results: [Entry]

        struct Entry: Decodable {
            let connection: ConnectionKind
            let test: TestResult
        }
    }

    private var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            return try Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        }
        return decoder
    }
}
