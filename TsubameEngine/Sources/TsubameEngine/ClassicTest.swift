import Foundation

/// The addresses of a classic test: where it downloads, where it uploads, and the small request of its ping.
///
/// A server in Apple's format that does not offer HTTP/2 gets the classic test on its settings file's addresses
/// (`ResponsivenessAddresses`).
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

extension TestRun {
    /// The classic test (spec 3.1): ping, then download, then upload, as issue 23 describes them.
    ///
    /// This is the procedure in time, read from top to bottom. It waits, starts, stops and passes numbers along:
    /// `Numbers` makes every calculation, and `Connection` does everything URLSession.
    func classicTest(_ addresses: ClassicAddresses) async throws -> TestResult {
        let pings = try await measurePing(addresses.ping)
        let ping = Numbers.trimmedMean(pings.map(\.value))
        let download = try await measure(.download, at: addresses.download, ping: ping, busyPing: addresses.ping)
        let upload = try await measure(.upload, at: addresses.upload, ping: ping, busyPing: addresses.ping)
        var metrics = download.merging(upload) { $1 }
        metrics[.ping] = MetricResult(value: ping, confidence: nil, readings: pings)
        metrics[.jitter] = MetricResult(value: Numbers.jitter(pings.map(\.value)), confidence: nil, readings: [])
        return result(metrics)
    }

    // MARK: Ping

    /// Before any load, the ping's small requests, one after another on one open connection.
    ///
    /// A failed one ends the test: a server that cannot be reached fails after one timeout, not after twenty, and one
    /// that answers with another status is not measured, because the ping sizes the upload bodies.
    private func measurePing(_ request: Request) async throws -> [Reading] {
        let connection = makeConnection()
        defer { connection.close() }
        var readings: [Reading] = []
        for _ in 0..<Settings.pingCount {
            let answer = try await connection.run(request)
            if let time = answer.time {
                readings.append(record(.ping, milliseconds: time))
            }
        }
        return readings
    }

    // MARK: Load

    /// One direction under load, with ping while busy beside it. The direction ends when its speed is stable, or after
    /// the most steps.
    ///
    /// - Parameter ping: The ping measured before the load, in milliseconds. It sizes the upload bodies.
    private func measure(
        _ direction: Direction,
        at address: URL,
        ping: Double?,
        busyPing request: Request
    ) async throws -> [Metric: MetricResult] {
        let busyPings = Shared<[Reading]>([])
        return try await load(direction, at: address, upload: .inBodies(ping: (ping ?? 0) / 1000)) { _ in
            try await pingWhileBusy(direction, request, into: busyPings)
        } end: { steps in
            guard steps.stableStep != nil || steps.count == Settings.maxSteps else { return nil }
            let pings = busyPings.value.filter { $0.time <= steps.ends.last! }
            return [
                direction.speed: steps.speed,
                direction.busyPing: MetricResult(
                    value: Numbers.trimmedMean(pings, inLastStepsOf: steps.ends),
                    confidence: nil,
                    readings: pings
                ),
            ]
        }
    }

    /// Ping while the line is busy: the ping's small request, repeated on a connection of its own, with at least the
    /// interval from one start to the next. A ping that fails is left out.
    private func pingWhileBusy(
        _ direction: Direction,
        _ request: Request,
        into readings: Shared<[Reading]>
    ) async throws -> Never {
        let connection = makeConnection()
        defer { connection.close() }
        while true {
            let started = ContinuousClock.now
            if let answer = try? await connection.run(request), let time = answer.time {
                let reading = record(direction.busyPing, milliseconds: time)
                readings.modify { $0.append(reading) }
            }
            try await Task.sleep(until: started + Settings.busyPingInterval)
        }
    }
}
