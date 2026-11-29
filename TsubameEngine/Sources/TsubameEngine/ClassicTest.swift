import Foundation

/// The addresses of a classic test: where it downloads, where it uploads, and the small request of its ping.
struct ClassicAddresses: Sendable {
    var download: URL
    var upload: URL
    var ping: Request

    /// A LibreSpeed server, from the address of its page. The paths work in the Go edition and the PHP edition.
    /// `ckSize=1024` asks for 1024 MiB, the most the server gives; without it a download is only 4 MiB.
    static func libreSpeed(_ address: URL) -> ClassicAddresses {
        let empty = address.resolving("backend/empty.php")
        return ClassicAddresses(download: address.resolving("backend/garbage.php?ckSize=1024"), upload: empty, ping: .get(empty))
    }

    /// An OpenSpeedTest server, from the address of its page: `downloading` (30 MiB) and `upload`, below it. Its ping
    /// asks for the headers only of `upload`.
    static func openSpeedTest(_ address: URL) -> ClassicAddresses {
        let upload = address.resolving("upload")
        return ClassicAddresses(download: address.resolving("downloading"), upload: upload, ping: .head(upload))
    }

    /// Any address. It has no ping address, so its ping asks for the headers only of the download address.
    static func anyAddress(download: URL, upload: URL) -> ClassicAddresses {
        ClassicAddresses(download: download, upload: upload, ping: .head(download))
    }
}

private extension URL {
    /// A path resolved against this address, as a browser resolves a link on the page at this address.
    func resolving(_ path: String) -> URL {
        URL(string: path, relativeTo: self)!.absoluteURL
    }
}

/// The classic test (spec 3.1): ping, then download, then upload, as issue 23 describes them.
///
/// This is the procedure in time, read from top to bottom. It waits, starts, stops and passes numbers along: `Numbers`
/// makes every calculation, and `Connection` does everything URLSession.
struct ClassicTest: Sendable {
    let server: Server
    let addresses: ClassicAddresses
    /// Hands each reading to the caller as it is taken.
    let report: @Sendable (TestUpdate) -> Void

    private let date = Date.now
    private let start = ContinuousClock.now
    private let traffic = Shared(Traffic())

    init(server: Server, addresses: ClassicAddresses, report: @escaping @Sendable (TestUpdate) -> Void) {
        self.server = server
        self.addresses = addresses
        self.report = report
    }

    func run() async throws -> TestResult {
        let pings = try await measurePing()
        let ping = Numbers.trimmedMean(pings.map(\.value))
        let download = try await load(.download, ping: (ping ?? 0) / 1000)
        let upload = try await load(.upload, ping: (ping ?? 0) / 1000)
        let traffic = traffic.value
        return TestResult(
            server: server,
            date: date,
            duration: seconds(since: start),
            bytesSent: traffic.sent,
            bytesReceived: traffic.received,
            metrics: [
                .ping: MetricResult(value: ping, confidence: nil, readings: pings),
                .jitter: MetricResult(value: Numbers.jitter(pings.map(\.value)), confidence: nil, readings: []),
                .downloadSpeed: download.speed,
                .downloadBusyPing: download.busyPing,
                .uploadSpeed: upload.speed,
                .uploadBusyPing: upload.busyPing,
            ]
        )
    }

    // MARK: Ping

    /// Before any load, the ping's small requests, one after another on one open connection.
    ///
    /// A failed one ends the test: a server that cannot be reached fails after one timeout, not after twenty, and one
    /// that answers with another status is not measured, because the ping sizes the upload bodies.
    private func measurePing() async throws -> [Reading] {
        let connection = makeConnection()
        defer { connection.close() }
        var readings: [Reading] = []
        for _ in 0..<Settings.pingCount {
            let answer = try await connection.run(addresses.ping)
            if let time = answer.time {
                readings.append(record(.ping, milliseconds: time))
            }
        }
        return readings
    }

    // MARK: Load

    private enum Direction {
        case download, upload

        var speed: Metric {
            switch self {
            case .download: .downloadSpeed
            case .upload: .uploadSpeed
            }
        }

        var busyPing: Metric {
            switch self {
            case .download: .downloadBusyPing
            case .upload: .uploadBusyPing
            }
        }
    }

    private struct Outcome: Sendable {
        var speed: MetricResult
        var busyPing: MetricResult
    }

    /// One direction under load (draft 5.4). It starts with one connection and adds one each step, up to the most;
    /// beside them, ping while busy runs on a connection of its own. The steps end the direction. A load request that
    /// fails ends the test with its failure (draft 5.4).
    ///
    /// - Parameter ping: The ping measured before the load, in seconds. It sizes the upload bodies.
    private func load(_ direction: Direction, ping: TimeInterval) async throws -> Outcome {
        let begin = ContinuousClock.now
        let moved = Shared<Int64>(0)
        let busyPings = Shared<[Reading]>([])
        // Every upload body is a slice of this one: the system then sets its length, and nothing is copied. Its content
        // is irrelevant (draft 7).
        let payload = direction == .upload ? Data(count: Settings.largestUploadBody) : Data()
        return try await withThrowingTaskGroup(of: Outcome.self) { group in
            for index in 0..<Settings.maxConnections {
                group.addTask {
                    try await Task.sleep(until: begin + Settings.step * index)
                    switch direction {
                    case .download: try await carryDownload(counting: moved)
                    case .upload: try await carryUpload(payload, counting: moved, ping: ping)
                    }
                }
            }
            group.addTask { try await pingWhileBusy(direction, into: busyPings) }
            group.addTask { try await takeSteps(direction, begin: begin, moved: moved, busyPings: busyPings) }
            // The steps are the one task that ends without failing; every other one ends only by failing.
            let outcome = try await group.next()!
            group.cancelAll()
            return outcome
        }
    }

    /// Each step, the body bytes moved since the step before and the average speed. The direction ends when the speed
    /// is stable or after the most steps, and its numbers are those taken at that moment: what arrives later counts
    /// nothing.
    private func takeSteps(
        _ direction: Direction,
        begin: ContinuousClock.Instant,
        moved: Shared<Int64>,
        busyPings: Shared<[Reading]>
    ) async throws -> Outcome {
        var bytesPerStep: [Int64] = []
        var averages: [Double] = []
        var readings: [Reading] = []
        var stepEnds = [(begin - start) / .seconds(1)]
        var counted: Int64 = 0
        while true {
            // A tight tolerance, because an average divides by the steps' whole time: with the system's own leeway a
            // step ended up to 55 ms late, and a window of 4.05 seconds read 1.25% high.
            try await Task.sleep(until: begin + Settings.step * (bytesPerStep.count + 1), tolerance: .milliseconds(1))
            let total = moved.value
            bytesPerStep.append(total - counted)
            counted = total
            let average = Numbers.averageSpeed(bytesPerStep: bytesPerStep)
            averages.append(average)
            let reading = record(direction.speed, average)
            readings.append(reading)
            stepEnds.append(reading.time)

            let isStable = Numbers.isStable(averages)
            guard isStable || bytesPerStep.count == Settings.maxSteps else { continue }
            // A speed of zero is no result: the line went dead, as it can while the interface stays up, or it never
            // carried anything. A stable speed is never zero, so this is a direction that ran all its steps. While a
            // direction still adds connections, nothing in the count tells a dead line from a slow upload, whose 16 KiB
            // bodies may not end for seconds; at its end, they have.
            guard average > 0 else { throw TestFailure.unreachable }
            let pings = busyPings.value.filter { $0.time <= reading.time }
            return Outcome(
                speed: MetricResult(
                    value: average,
                    confidence: Numbers.confidence(isStable: isStable, steps: bytesPerStep.count),
                    readings: readings
                ),
                busyPing: MetricResult(value: Numbers.busyPing(pings, stepEnds: stepEnds), confidence: nil, readings: pings)
            )
        }
    }

    /// A connection that carries the download: one request after another, its body bytes counted as they arrive. A
    /// request that ends without any body bytes has failed.
    private func carryDownload(counting moved: Shared<Int64>) async throws -> Never {
        let connection = makeConnection()
        defer { connection.close() }
        while true {
            let answer = try await connection.run(.get(addresses.download), receiving: moved)
            guard answer.bytesReceived > 0 else { throw TestFailure.wrongAnswer }
        }
    }

    /// A connection that carries the upload: one request after another, each body sized from the request before.
    ///
    /// A request counts what it sent when it ends with a 2xx answer, because only then is it known to have arrived:
    /// URLSession counts upload bytes when it takes them, well before they leave the device (spec 6). It counts at
    /// most its body, so that a body sent again counts once.
    ///
    /// - Parameter ping: The ping measured before the load, in seconds.
    private func carryUpload(_ payload: Data, counting moved: Shared<Int64>, ping: TimeInterval) async throws -> Never {
        let connection = makeConnection()
        defer { connection.close() }
        var size = Settings.smallestUploadBody
        while true {
            let answer = try await connection.run(.post(addresses.upload, body: payload.prefix(size)))
            let sent = min(answer.bytesSent, Int64(size))
            moved.modify { $0 += sent }
            size = Numbers.nextUploadBody(after: size, sent: sent, time: answer.time, ping: ping)
        }
    }

    /// Ping while the line is busy: the ping's small request, repeated on a connection of its own, with at least the
    /// interval from one start to the next. A ping that fails is left out.
    private func pingWhileBusy(_ direction: Direction, into readings: Shared<[Reading]>) async throws -> Never {
        let connection = makeConnection()
        defer { connection.close() }
        while true {
            let started = ContinuousClock.now
            if let answer = try? await connection.run(addresses.ping), let time = answer.time {
                let reading = record(direction.busyPing, milliseconds: time)
                readings.modify { $0.append(reading) }
            }
            try await Task.sleep(until: started + Settings.busyPingInterval)
        }
    }

    // MARK: Helpers

    private func makeConnection() -> Connection {
        Connection(trustsAnyCertificate: server.skipsCertificateCheck, traffic: traffic)
    }

    /// A reading taken now, which is also reported.
    private func record(_ metric: Metric, _ value: Double) -> Reading {
        let reading = Reading(time: seconds(since: start), value: value)
        report(.reading(metric, reading))
        return reading
    }

    /// A reading of a time given in seconds, in milliseconds.
    private func record(_ metric: Metric, milliseconds time: TimeInterval) -> Reading {
        record(metric, time * 1000)
    }

    private func seconds(since instant: ContinuousClock.Instant) -> TimeInterval {
        (ContinuousClock.now - instant) / .seconds(1)
    }
}
