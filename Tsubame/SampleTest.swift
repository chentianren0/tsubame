#if DEBUG
import Foundation
import SwiftData
import TsubameEngine

/// A sample test (spec 4): the readings of one of the sample results, in
/// their own time, through the path of a real test, without the network. Its
/// result is not saved. It is in the debug build only, where it serves the
/// design work and the interface tests.
enum SampleTest: String {
    /// Apple's test, on Wi-Fi.
    case apple
    /// A classic test against a LibreSpeed server, on Wi-Fi.
    case classic
    /// Apple's test, which fails a few seconds into its download.
    case failure

    /// Whether to start a test as the app opens, for screenshots of a running
    /// test: the launch argument `-startsTest YES`. It says so once in a
    /// launch: the Test screen appears again each time the user comes back to
    /// Test, and that starts no other test.
    static func startsAtLaunch() -> Bool {
        defer { launchStartAsked = true }
        return !launchStartAsked && UserDefaults.standard.bool(forKey: "startsTest")
    }

    private static var launchStartAsked = false

    /// The sample that Start plays in place of a real test, or nil for a real
    /// test: the launch argument `-sampleTest` with a case's name. Only the
    /// launch argument chooses it: a value stored in the user defaults, where
    /// an earlier debug build kept its choice, is not read.
    static var chosen: SampleTest? {
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        return (arguments["sampleTest"] as? String).flatMap(SampleTest.init)
    }

    /// The sample result whose page the app shows as it opens, without
    /// running a test: the launch argument `-sampleResult` with the result's
    /// place in the sample file, from 1. The Test screen shows it as the
    /// result of the last test. It says so once in a launch, as
    /// `startsAtLaunch` does.
    static func resultAtLaunch() -> ResultsExport.Entry? {
        defer { launchResultAsked = true }
        let place = UserDefaults.standard.integer(forKey: "sampleResult")
        guard !launchResultAsked, samples.indices.contains(place - 1) else { return nil }
        return samples[place - 1]
    }

    private static var launchResultAsked = false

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

extension ModelContext {
    /// Keeps the sample results and failed tests (spec 4), for judging History
    /// without running tests: History's menu offers them in the debug build.
    func keepSampleResults() throws {
        let samples = try ResultsExport.samples()
        for sample in samples.results {
            insert(StoredResult(sample.test, connection: sample.connection))
        }
        for failed in samples.failedTests {
            insert(StoredFailure(failed))
        }
        try save()
    }
}

extension StoredFailure {
    /// A failed test of the sample file, to be kept.
    convenience init(_ failed: ResultsExport.FailedTest) {
        self.init(failed.reason, server: failed.server, date: failed.date, duration: failed.duration, connection: failed.connection)
    }
}

/// A store of the app's own in memory for this launch (spec 4), which leaves
/// the store on the device as it was: for the interface tests and for
/// screenshots. It is in the debug build only.
enum SampleStore: String {
    /// Nothing kept, with the launch argument `-store empty`.
    case empty
    /// The sample results and failed tests, with the launch argument
    /// `-store samples`.
    case samples

    /// The store that the launch argument chooses, or nil for the store on
    /// the device. Only the launch argument chooses it, as for `SampleTest`.
    static var chosen: SampleStore? {
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        return (arguments["store"] as? String).flatMap(SampleStore.init)
    }
}
#endif
