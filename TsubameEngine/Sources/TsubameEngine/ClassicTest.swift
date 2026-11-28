import Foundation

/// The classic test (spec 3.1): ping before any load, then download, then upload, each direction with ping on a
/// connection of its own alongside.
///
/// This is the procedure in time, from top to bottom. It waits, starts, stops and passes numbers along. The numbers
/// work out what they add up to, and the connections do everything URLSession.
struct ClassicTest: Sendable {
    let server: Server
    let addresses: ClassicAddresses
    /// The hosts whose certificates are not checked.
    let uncheckedHosts: Set<String>
    /// Called with each reading as it is taken.
    let report: @Sendable (Metric, Reading) -> Void
    /// When the test started.
    private let date = Date.now
    /// When the test started, by the clock that times its steps and its readings.
    private let start = ContinuousClock.now

    init(
        server: Server,
        addresses: ClassicAddresses,
        uncheckedHosts: Set<String>,
        report: @escaping @Sendable (Metric, Reading) -> Void
    ) {
        self.server = server
        self.addresses = addresses
        self.uncheckedHosts = uncheckedHosts
        self.report = report
    }

    func run() async throws -> TestResult {
        let pings = try await ping()
        let ping = MetricResult(value: trimmedMean(of: pings.readings), confidence: nil, readings: pings.readings)
        // The ping before the load sizes the upload bodies; there is none when every ping was answered wrongly.
        let pingTime = Duration.milliseconds(ping.value ?? 0)
        let download = try await measure(.download, ping: pingTime)
        let upload = try await measure(.upload, ping: pingTime)

        let connections = [pings.connection] + download.connections + upload.connections
        return TestResult(
            server: server,
            date: date,
            duration: elapsed,
            bytesSent: connections.reduce(0) { $0 + $1.bytesSent },
            bytesReceived: connections.reduce(0) { $0 + $1.bytesReceived },
            metrics: [
                .ping: ping,
                .jitter: MetricResult(value: jitter(of: pings.readings), confidence: nil, readings: []),
                .downloadSpeed: download.speed,
                .downloadBusyPing: download.busyPing,
                .uploadSpeed: upload.speed,
                .uploadBusyPing: upload.busyPing,
            ]
        )
    }

    /// Ping: before any load, small requests one after another on one open connection.
    private func ping() async throws -> (readings: [Reading], connection: Connection) {
        let connection = Connection(uncheckedHosts: uncheckedHosts)
        defer { connection.close() }
        var readings: [Reading] = []
        for _ in 1...Settings.pings {
            // A ping that URLSession reports as failed stops the test, as a failed load connection does: a server that
            // cannot be reached then fails after one timeout, not after twenty. A ping that is answered with a status
            // that is not 2xx is left out of the readings.
            if let time = try await connection.time(addresses.ping) {
                readings.append(reading(.ping, time))
            }
        }
        return (readings, connection)
    }

    /// What a direction measured, with the connections it used, now closed.
    private struct Measured {
        var speed: MetricResult
        var busyPing: MetricResult
        var connections: [Connection]
    }

    /// One direction: one load connection, and one more each step up to 16, until the speed is stable or 20 steps
    /// have passed. Ping runs alongside on a connection of its own.
    private func measure(_ direction: Direction, ping: Duration) async throws -> Measured {
        let begin = ContinuousClock.now
        let pinging = Connection(uncheckedHosts: uncheckedHosts)
        var loads: [Connection] = []
        defer {
            pinging.close()
            loads.forEach { $0.close() }
        }
        var speed = Speed()
        /// The time of the last step, which ends the direction.
        var end: TimeInterval = 0
        let busyPings = try await withThrowingTaskGroup(of: [Reading].self) { group in
            group.addTask { await keepPinging(on: pinging, as: direction.busyPingMetric) }
            for step in 1...Settings.maximumSteps {
                if loads.count < Settings.maximumLoadConnections {
                    let load = Connection(uncheckedHosts: uncheckedHosts)
                    load.startLoading(direction, at: addresses.load(direction), ping: ping)
                    loads.append(load)
                }
                try await Task.sleep(until: begin + Settings.step * step)
                if let failure = loads.lazy.compactMap(\.failure).first {
                    throw failure
                }
                end = elapsed
                let average = speed.addStep(moved: loads.map { $0.bytes(direction) }, at: end)
                report(direction.speedMetric, average)
                if speed.isStable {
                    break
                }
            }
            group.cancelAll()
            return try await group.next() ?? []
        }
        // A direction that moved no bytes gives a failure, not a speed of zero.
        guard speed.value != nil else {
            throw TestFailure.wrongAnswer
        }
        let busyPing = trimmedMean(of: lastSteps(of: busyPings, upTo: end))
        return Measured(
            speed: speed.result,
            busyPing: MetricResult(value: busyPing, confidence: nil, readings: busyPings),
            connections: [pinging] + loads
        )
    }

    /// Ping while the line is busy: the small request again and again on its own connection, one after another, with
    /// at least 100 ms from one start to the next, until cancelled. A request that fails is left out of the readings.
    private func keepPinging(on connection: Connection, as metric: Metric) async -> [Reading] {
        var readings: [Reading] = []
        while !Task.isCancelled {
            let started = ContinuousClock.now
            if let time = try? await connection.time(addresses.ping) {
                readings.append(reading(metric, time))
            }
            try? await Task.sleep(until: started + Settings.busyPingInterval)
        }
        return readings
    }

    /// A reading of a small request's time, in milliseconds, taken now and reported.
    private func reading(_ metric: Metric, _ time: Duration) -> Reading {
        let reading = Reading(time: elapsed, value: time / .milliseconds(1))
        report(metric, reading)
        return reading
    }

    /// Seconds since the test started.
    private var elapsed: TimeInterval {
        start.duration(to: .now) / .seconds(1)
    }
}

private extension Direction {
    var speedMetric: Metric {
        switch self {
        case .download: .downloadSpeed
        case .upload: .uploadSpeed
        }
    }

    var busyPingMetric: Metric {
        switch self {
        case .download: .downloadBusyPing
        case .upload: .uploadBusyPing
        }
    }
}
