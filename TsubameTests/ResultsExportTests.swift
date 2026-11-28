import Foundation
import Testing
import TsubameEngine
@testable import Tsubame

/// The JSON file that History exports.
@MainActor
struct ResultsExportTests {
    /// The file's form, written out by hand. When this test fails because the
    /// form changed, raise the version in `ResultsExport`. Once the app has
    /// shipped, such a change may also break results already stored, which a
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

        let exported = try JSONSerialization.jsonObject(with: ResultsExport([newer, older]).json()) as? NSDictionary
        let expected = try JSONSerialization.jsonObject(with: Data("""
            {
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
              "version": 1
            }
            """.utf8)) as? NSDictionary
        #expect(exported == expected)
    }
}
