import Foundation

/// A test against one server.
///
/// ```swift
/// for try await event in SpeedTest(server: server).run() {
///     switch event {
///     case .reading(let metric, let reading): …
///     case .finished(let result): …
///     }
/// }
/// ```
public struct SpeedTest: Sendable {
    public let server: Server
    private let network: any Network
    private let clock: any Clock<Duration>

    public init(server: Server) {
        self.init(server: server, network: URLSessionNetwork(), clock: ContinuousClock())
    }

    /// Tests put a fake network and a clock of their own in place of URLSession and the system's clock.
    init(server: Server, network: any Network, clock: any Clock<Duration>) {
        self.server = server
        self.network = network
        self.clock = clock
    }

    /// Starts the test.
    ///
    /// The stream gives readings while the test runs, then the result, and then it ends.
    /// If the test fails, the stream ends with the error: a ``TestError``, or the `URLError` of a request that failed.
    ///
    /// To stop the test, cancel the task that reads the stream. A stopped test gives no result.
    public func run() -> AsyncThrowingStream<TestEvent, any Error> {
        let (stream, continuation) = AsyncThrowingStream<TestEvent, any Error>.makeStream()
        let clock = clock  // From a local, the compiler opens the existential for `measure`; from `self` it does not.
        let task = Task {
            do {
                let result = try await measure(clock: clock) { _ = continuation.yield($0) }
                continuation.yield(.finished(result))
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
        return stream
    }
}

/// What a running test reports.
public enum TestEvent: Sendable {
    /// A new reading of one metric.
    case reading(Metric, Reading)
    /// The test has ended with this result. It is the last event.
    case finished(TestResult)
}

/// Why a test failed, when the cause is not a request that failed.
public enum TestError: Error, Sendable, Equatable {
    /// The server answered a request with this HTTP status, which is not a success.
    case httpStatus(Int)
    /// The server is in Apple's format, whose test (issue 5) is not built yet.
    case unsupportedServer
}

/// The engine's timing settings, in one place so that they can be changed in code (spec 3.1).
enum Settings {
    /// One step of a measurement: Apple's 1 second, in place of the draft's 5.
    static let step = Duration.seconds(1)
    /// The steps in one direction of a test, which stops after about 20 seconds.
    static let steps = 20
}

extension SpeedTest {
    /// What the readings of the simple measurement add up to.
    private struct Measured: Sendable {
        var readings: [Reading] = []
        /// The bytes received by the time of the last reading.
        var bytes: Int64 = 0
        /// Seconds from the start of the test to the last reading.
        var seconds: Double = 0
    }

    /// The simple measurement: a download from one address over one connection, with a reading each second,
    /// stopping after about 20 seconds. The classic test (issue 4) replaces it.
    private func measure<C: Clock<Duration>>(
        clock: C,
        report: @escaping @Sendable (TestEvent) -> Void
    ) async throws -> TestResult {
        guard let address = server.kind.downloadAddress else { throw TestError.unsupportedServer }
        let date = Date.now
        let start = clock.now
        let connection = network.makeConnection(skipsCertificateCheck: server.skipsCertificateCheck)
        defer { connection.close() }

        let measured = try await withThrowingTaskGroup(of: Measured.self) { group in
            group.addTask { try await Self.keepDownloading(address, on: connection) }
            group.addTask { try await Self.takeReadings(of: connection, clock: clock, start: start, report: report) }
            // The first task to end ends the test: the readings, after about 20 seconds,
            // or the download, only by failing. Its error is thrown here.
            let measured = try await group.next()!
            group.cancelAll()
            return measured
        }

        // Read once the download has ended, so that the data used includes what arrived after the stop.
        let bytesReceived = connection.bytesReceived
        let speed = MetricResult(
            value: Self.megabitsPerSecond(measured.bytes, in: measured.seconds),
            confidence: nil,
            readings: measured.readings
        )
        return TestResult(
            server: server,
            date: date,
            duration: measured.seconds,
            bytesSent: 0,
            bytesReceived: bytesReceived,
            metrics: [.downloadSpeed: speed]
        )
    }

    /// Downloads `address` again and again: when a request ends, the next starts at once (issue 4).
    /// It never returns. It throws when a request fails, and when the task is cancelled.
    private static func keepDownloading(_ address: URL, on connection: any Connection) async throws -> Never {
        while true {
            try Task.checkCancellation()
            let status = try await connection.download(address)
            guard (200..<300).contains(status) else { throw TestError.httpStatus(status) }
        }
    }

    /// Reads the bytes received at each step and reports the speed over that step.
    /// The last reading is taken at the moment the test stops, before the download is cancelled.
    private static func takeReadings<C: Clock<Duration>>(
        of connection: any Connection,
        clock: C,
        start: C.Instant,
        report: @Sendable (TestEvent) -> Void
    ) async throws -> Measured {
        var measured = Measured()
        for step in 1...Settings.steps {
            try await clock.sleep(until: start.advanced(by: Settings.step * step), tolerance: nil)
            let seconds = start.duration(to: clock.now) / .seconds(1)
            let bytes = connection.bytesReceived
            let reading = Reading(
                time: seconds,
                value: megabitsPerSecond(bytes - measured.bytes, in: seconds - measured.seconds)
            )
            measured.readings.append(reading)
            measured.bytes = bytes
            measured.seconds = seconds
            report(.reading(.downloadSpeed, reading))
        }
        return measured
    }

    private static func megabitsPerSecond(_ bytes: Int64, in seconds: Double) -> Double {
        Double(bytes) * 8 / 1_000_000 / seconds
    }
}
