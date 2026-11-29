import Foundation

/// One run of a test: what its procedures share.
///
/// The classic test and the Responsiveness test are procedures of a run, in their own files. A run that begins as a
/// Responsiveness test and finds no HTTP/2 goes on as a classic test, so its duration and its data count from the
/// start.
struct TestRun: Sendable {
    let server: Server
    /// Hands each reading to the caller as it is taken.
    let report: @Sendable (TestUpdate) -> Void

    let date = Date.now
    let start = ContinuousClock.now
    let traffic = Shared(Traffic())

    init(server: Server, report: @escaping @Sendable (TestUpdate) -> Void) {
        self.server = server
        self.report = report
    }

    /// The result of the run, with the metrics it measured.
    func result(_ metrics: [Metric: MetricResult]) -> TestResult {
        let traffic = traffic.value
        return TestResult(
            server: server,
            date: date,
            duration: seconds(since: start),
            bytesSent: traffic.sent,
            bytesReceived: traffic.received,
            metrics: metrics
        )
    }

    func makeConnection() -> Connection {
        Connection(trustsAnyCertificate: server.skipsCertificateCheck, traffic: traffic)
    }

    /// A reading taken now, which is also reported.
    func record(_ metric: Metric, _ value: Double) -> Reading {
        let reading = Reading(time: seconds(since: start), value: value)
        report(.reading(metric, reading))
        return reading
    }

    /// A reading of a time given in seconds, in milliseconds.
    func record(_ metric: Metric, milliseconds time: TimeInterval) -> Reading {
        record(metric, time * 1000)
    }

    func seconds(since instant: ContinuousClock.Instant) -> TimeInterval {
        (ContinuousClock.now - instant) / .seconds(1)
    }
}
