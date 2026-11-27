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

/// A number that a test measures. The classic test (issue 4) and the Responsiveness test (issue 5) define how.
public enum Metric: String, Sendable, Codable, CodingKeyRepresentable, CaseIterable {
    /// Download speed, in megabits per second. A megabit is 1,000,000 bits.
    case downloadSpeed
    /// Upload speed, in megabits per second.
    case uploadSpeed
    /// Ping before any load, in milliseconds. Classic test.
    case ping
    /// Jitter of the ping readings, in milliseconds. Classic test.
    case jitter
    /// Ping while the download loads the line, in milliseconds. Classic test.
    case downloadBusyPing
    /// Ping while the upload loads the line, in milliseconds. Classic test.
    case uploadBusyPing
    /// Responsiveness while the download loads the line, in round trips per minute. Responsiveness test.
    case downloadResponsiveness
    /// Responsiveness while the upload loads the line, in round trips per minute. Responsiveness test.
    case uploadResponsiveness
    /// Idle delay, in milliseconds. Responsiveness test.
    case idleDelay
}

/// One measured number: its value, how sure it is, and the readings over time behind it.
public struct MetricResult: Sendable, Codable, Hashable {
    /// The number, in its metric's unit.
    public var value: Double
    /// How sure the number is, for the metrics the draft gives one: speed and responsiveness (draft 5.4.1).
    public var confidence: Confidence?
    /// The readings behind the number, oldest first.
    public var readings: [Reading]

    public init(value: Double, confidence: Confidence?, readings: [Reading]) {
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
