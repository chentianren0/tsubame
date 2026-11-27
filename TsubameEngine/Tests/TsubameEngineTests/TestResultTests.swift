import Foundation
import Testing
@testable import TsubameEngine

struct TestResultTests {
    /// A result that holds every metric, as no single test does. Some have readings but no value.
    let result = TestResult(
        server: Server(.libreSpeed(address: URL(string: "http://127.0.0.1:8989")!)),
        date: Date(timeIntervalSinceReferenceDate: 816_000_000),
        duration: 43.5,
        bytesSent: 120_000_000,
        bytesReceived: 900_000_000,
        metrics: Dictionary(uniqueKeysWithValues: Metric.allCases.enumerated().map { index, metric in
            (metric, MetricResult(
                value: index % 5 == 0 ? nil : Double(index) + 0.5,
                confidence: [nil, .low, .medium, .high][index % 4],
                readings: [Reading(time: 1, value: Double(index)), Reading(time: 2.25, value: Double(index) + 1)]
            ))
        })
    )

    @Test("A result is saved and read back")
    func codable() throws {
        let data = try JSONEncoder().encode(result)
        #expect(try JSONDecoder().decode(TestResult.self, from: data) == result)
    }

    @Test("The metrics are saved as an object keyed by their names")
    func metricsAreKeyedByName() throws {
        let data = try JSONEncoder().encode(result)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let metrics = try #require(object["metrics"] as? [String: Any])
        #expect(Set(metrics.keys) == Set(Metric.allCases.map(\.rawValue)))
    }
}
