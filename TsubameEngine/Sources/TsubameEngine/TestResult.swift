import Foundation

/// What a test measured (spec 3.5).
public struct TestResult: Sendable, Codable, Hashable {
    /// The server, as it was when the test ran.
    public var server: Server
    /// When the test started.
    public var date: Date
    /// From the start of the test to its end, in seconds.
    public var duration: TimeInterval
    /// The body bytes sent by all requests of the test, as URLSession counts them.
    public var bytesSent: Int64
    /// The body bytes received by all requests of the test, as URLSession counts them.
    public var bytesReceived: Int64
    /// Every number the test measured. A test fills only the metrics it measures.
    public var metrics: [Metric: MetricResult]

    public init(
        server: Server,
        date: Date,
        duration: TimeInterval,
        bytesSent: Int64,
        bytesReceived: Int64,
        metrics: [Metric: MetricResult]
    ) {
        self.server = server
        self.date = date
        self.duration = duration
        self.bytesSent = bytesSent
        self.bytesReceived = bytesReceived
        self.metrics = metrics
    }
}

/// A number that a test measures. The classic test (issue 23) and the Responsiveness test (issue 24) define how.
///
/// Each case says the metric's unit and what its readings are.
public enum Metric: String, Sendable, Codable, CodingKeyRepresentable, CaseIterable {
    /// Download speed, in megabits per second. A megabit is 1,000,000 bits.
    /// Readings: the average each second.
    case downloadSpeed
    /// Upload speed, in megabits per second. Readings: the average each second.
    case uploadSpeed

    /// Ping before any load, in milliseconds. Classic test. Readings: its 20 readings.
    case ping
    /// Jitter, in milliseconds. Classic test. Readings: none of its own; they are the ping's.
    case jitter
    /// Ping while the download loads the line, in milliseconds. Classic test. Readings: each reading.
    case downloadBusyPing
    /// Ping while the upload loads the line, in milliseconds. Classic test. Readings: each reading.
    case uploadBusyPing

    /// Responsiveness while the download loads the line, in round trips per minute. Responsiveness test.
    /// Readings: the result of each second from the one in which the speed became stable, where it has one.
    case downloadResponsiveness
    /// The TCP handshake of a new connection while the download runs, in milliseconds. Its value is the trimmed mean
    /// behind the final responsiveness. Readings: every timing request of the direction.
    case downloadTCPHandshake
    /// The TLS handshake of a new connection while the download runs, divided by its number of round trips,
    /// in milliseconds. Its value is the trimmed mean behind the final responsiveness.
    /// Readings: every timing request of the direction.
    case downloadTLSHandshake
    /// A request on a new connection while the download runs, in milliseconds. Its value is the trimmed mean behind the
    /// final responsiveness. Readings: every timing request of the direction.
    case downloadNewConnectionRequest
    /// A request on a connection that carries the download, in milliseconds. Its value is the trimmed mean behind the
    /// final responsiveness. Readings: every timing request of the direction.
    case downloadLoadConnectionRequest

    /// Responsiveness while the upload loads the line, in round trips per minute. Responsiveness test.
    /// Readings: the result of each second from the one in which the speed became stable, where it has one.
    case uploadResponsiveness
    /// The TCP handshake of a new connection while the upload runs, in milliseconds. Its value is the trimmed mean
    /// behind the final responsiveness. Readings: every timing request of the direction.
    case uploadTCPHandshake
    /// The TLS handshake of a new connection while the upload runs, divided by its number of round trips,
    /// in milliseconds. Its value is the trimmed mean behind the final responsiveness.
    /// Readings: every timing request of the direction.
    case uploadTLSHandshake
    /// A request on a new connection while the upload runs, in milliseconds. Its value is the trimmed mean behind the
    /// final responsiveness. Readings: every timing request of the direction.
    case uploadNewConnectionRequest
    /// A request on a connection that carries the upload, in milliseconds. Its value is the trimmed mean behind the
    /// final responsiveness. Readings: every timing request of the direction.
    case uploadLoadConnectionRequest

    /// Idle delay, in milliseconds: the mean of its three times, leaving out a handshake under 1 ms and a request of
    /// zero. Responsiveness test.
    /// Readings: none of its own; they are in its three times.
    case idleDelay
    /// The TCP handshake of a new connection before any load, in milliseconds. Its value is the trimmed mean of its
    /// readings, of which none is dropped. Readings: its 8 readings.
    case idleTCPHandshake
    /// The TLS handshake of a new connection before any load, divided by its number of round trips, in milliseconds.
    /// Its value is the trimmed mean of its readings, of which none is dropped. Readings: its 8 readings.
    case idleTLSHandshake
    /// A request on a new connection before any load, in milliseconds. Its value is the trimmed mean of its readings,
    /// of which none is dropped. Readings: its 8 readings.
    case idleRequest
}

/// One measured number: its value, how sure it is, and the readings over time behind it.
public struct MetricResult: Sendable, Codable, Hashable {
    /// The number, in its metric's unit. It is nil when the test measured the metric but it has no value.
    public var value: Double?
    /// How sure the number is, for the metrics the draft gives one: speed and responsiveness (draft 5.4.1).
    public var confidence: Confidence?
    /// The readings behind the number, oldest first.
    public var readings: [Reading]

    public init(value: Double?, confidence: Confidence?, readings: [Reading]) {
        self.value = value
        self.confidence = confidence
        self.readings = readings
    }
}

/// How sure a measured number is (draft 5.4.1).
public enum Confidence: String, Sendable, Codable {
    case low
    case medium
    case high
}

/// One reading of a metric, taken while a test ran.
public struct Reading: Sendable, Codable, Hashable {
    /// Seconds from the start of the test to the moment the reading was taken.
    public var time: TimeInterval
    /// The reading, in its metric's unit.
    public var value: Double

    public init(time: TimeInterval, value: Double) {
        self.time = time
        self.value = value
    }
}
