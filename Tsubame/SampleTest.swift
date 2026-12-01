#if DEBUG
import Foundation
import TsubameEngine

/// A sample test (spec 4): the readings of one of the sample results, in
/// their own time, through the path of a real test, without the network. Its
/// result is not saved. It is in the debug build only, where it serves the
/// design work and the interface tests.
enum SampleTest: String, CaseIterable {
    /// Apple's test, on Wi-Fi.
    case apple
    /// A classic test against a LibreSpeed server, on Wi-Fi.
    case classic
    /// Apple's test, which fails a few seconds into its download.
    case failure

    /// The user default that names the sample that Start plays in place of a
    /// real test: a case's name, or empty for a real test. The Trial menu
    /// sets it, and so does the launch argument `-sampleTest`.
    static let key = "sampleTest"

    /// The user default that makes the app start a test as it opens, for
    /// screenshots of a running test: the launch argument `-startsTest YES`.
    static let startsKey = "startsTest"

    /// The sample that Start plays, or nil for a real test.
    static var chosen: SampleTest? {
        UserDefaults.standard.string(forKey: key).flatMap(SampleTest.init)
    }

    var server: Server {
        entry.test.server
    }

    var connection: ConnectionKind? {
        entry.connection
    }

    /// The sample's readings, each at its time, then its result. Stopped as a
    /// real test is: by cancelling the task that reads.
    func updates() -> AsyncThrowingStream<TestUpdate, any Error> {
        let result = entry.test
        let failsAt: TimeInterval? = self == .failure ? 4.2 : nil
        let readings = result.metrics
            .flatMap { metric, measured in measured.readings.map { (metric: metric, reading: $0) } }
            .filter { $0.reading.time < failsAt ?? .infinity }
            .sorted { $0.reading.time < $1.reading.time }
        return AsyncThrowingStream { continuation in
            let test = Task {
                let start = ContinuousClock.now
                do {
                    for (metric, reading) in readings {
                        try await Task.sleep(until: start + .seconds(reading.time), tolerance: .milliseconds(1))
                        continuation.yield(.reading(metric, reading))
                    }
                    try await Task.sleep(until: start + .seconds(failsAt ?? result.duration), tolerance: .milliseconds(1))
                    if failsAt != nil {
                        throw TestFailure.unreachable
                    }
                    continuation.yield(.finished(result))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in test.cancel() }
        }
    }

    /// The sample result that the test plays.
    private var entry: ResultsExport.Entry {
        let isChosen: (ResultsExport.Entry) -> Bool = switch self {
        case .apple, .failure: { $0.test.metrics[.idleDelay] != nil && $0.test.server == .apple }
        case .classic: { if case .libreSpeed = $0.test.server.kind { true } else { false } }
        }
        guard let entry = Self.samples.first(where: isChosen) else {
            fatalError("The sample results hold no result for the sample test \(rawValue).")
        }
        return entry
    }

    /// The sample results, read once: the file holds thousands of readings.
    private static let samples: [ResultsExport.Entry] = {
        do {
            return try ResultsExport.samples().results
        } catch {
            fatalError("The sample results could not be read: \(error)")
        }
    }()
}
#endif
