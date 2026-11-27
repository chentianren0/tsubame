import Foundation
import Testing
import TsubameEngine
@testable import Tsubame

/// The JSON file that History exports.
@MainActor
struct ResultsExportTests {
    /// The file's form, written out by hand. When this test fails because the
    /// form changed, raise the version in `ResultsExport`.
    @Test func exportHasItsDocumentedForm() throws {
        let stored = StoredResult(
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

        let exported = try JSONSerialization.jsonObject(with: ResultsExport([stored]).json()) as? NSDictionary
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
}
