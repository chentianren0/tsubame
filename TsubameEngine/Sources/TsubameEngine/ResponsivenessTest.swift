import Foundation

/// The addresses of a server in Apple's format, from its settings file (draft 8.1).
struct ResponsivenessAddresses: Sendable {
    /// The 1-byte file, which the timing requests ask for.
    var small: URL
    /// The large file, which the download asks for.
    var large: URL
    /// Where the upload goes.
    var upload: URL

    /// Apple's settings address: the built-in server's. It leads to different networks by place and by hour.
    static let apple = URL(string: "https://mensura.cdn-apple.com/api/v1/gm/config")!

    /// The addresses in a settings file: JSON with `version` and, under `urls`, the three addresses.
    ///
    /// Where one of the three names is missing, Apple's older name for the same address is read in its place. The draft
    /// says to ignore such a file (8.1), but one of the networks behind Apple's address has its upload address under the
    /// older name only. Every other field is ignored, as the draft requires, `test_endpoint` among them: URLSession
    /// offers no way to choose where a name leads (spec 6). A name that appears twice is not looked for.
    ///
    /// - Throws: `TestFailure.wrongAnswer` when the file is not such JSON, when `version` is not 1, when one of the
    ///   three addresses is missing under both names, when the three are not on one host, or when they are not `https`.
    ///   The test needs HTTP/2, and URLSession uses HTTP/2 only over HTTPS (spec 3.2).
    init(settings: Data) throws {
        guard let file = try? JSONDecoder().decode(SettingsFile.self, from: settings),
              file.version == 1,
              let small = file.urls.small ?? file.urls.olderSmall,
              let large = file.urls.large ?? file.urls.olderLarge,
              let upload = file.urls.upload ?? file.urls.olderUpload
        else { throw TestFailure.wrongAnswer }
        let host = small.host()?.lowercased()
        guard host != nil,
              [small, large, upload].allSatisfy({ $0.scheme?.lowercased() == "https" && $0.host()?.lowercased() == host })
        else { throw TestFailure.wrongAnswer }
        self.small = small
        self.large = large
        self.upload = upload
    }

    /// The addresses of the classic test, for a server that does not offer HTTP/2: the large file for download, the
    /// upload address, and the 1-byte file for ping.
    var classic: ClassicAddresses {
        ClassicAddresses(download: large, upload: upload, ping: .get(small))
    }
}

/// The fields of a settings file that the test reads.
private struct SettingsFile: Decodable {
    struct URLs: Decodable {
        var small: URL?
        var large: URL?
        var upload: URL?
        var olderSmall: URL?
        var olderLarge: URL?
        var olderUpload: URL?

        enum CodingKeys: String, CodingKey {
            case small = "small_download_url"
            case large = "large_download_url"
            case upload = "upload_url"
            case olderSmall = "small_https_download_url"
            case olderLarge = "large_https_download_url"
            case olderUpload = "https_upload_url"
        }
    }

    var version: Int
    var urls: URLs
}

extension TestRun {
    /// Apple's Responsiveness test (spec 3.1), from the IETF draft `draft-ietf-ippm-responsiveness` (version 09), as
    /// issue 24 describes it: the settings file, the idle delay, then download and upload, each with its
    /// responsiveness. A server that does not offer HTTP/2 gets the classic test on the file's addresses.
    ///
    /// This is the procedure in time, read from top to bottom. It waits, starts, stops and passes numbers along:
    /// `Numbers` makes every calculation, and `Connection` does everything URLSession.
    func responsivenessTest(settings: URL) async throws -> TestResult {
        let addresses = try await fetchAddresses(settings)

        // The first timing request tells the protocol, which the server chose when the connection was set up. Over
        // HTTP/1.1 a timing request cannot share a connection that carries the load, and URLSession does not give the
        // system's own round-trip estimate, which the draft lets a client use in its place (draft 5.3).
        let first = try await requestOnNewConnection(addresses.small)
        guard first.protocolName == "h2" else { return try await classicTest(addresses.classic) }

        // Before any load, timing requests on new connections, one after another. A failed one ends the test, as the
        // classic test's ping does: a server that cannot be reached fails after one timeout.
        let idle = Shared(Timings())
        let idleMetrics = (tcp: Metric.idleTCPHandshake, tls: Metric.idleTLSHandshake, request: Metric.idleRequest)
        record(first, as: idleMetrics, into: idle)
        for _ in 1..<Settings.idleRequestCount {
            record(try await requestOnNewConnection(addresses.small), as: idleMetrics, into: idle)
        }
        let idleTimings = idle.value
        let tcp = Numbers.trimmedMean(idleTimings.tcp.map(\.value))
        let tls = Numbers.trimmedMean(idleTimings.tls.map(\.value))
        let request = Numbers.trimmedMean(idleTimings.newRequest.map(\.value))

        // The idle request sizes the upload bodies, as the classic test's ping does: both wait one round trip for
        // their answer on a connection that is already open.
        let ping = (request ?? 0) / 1000
        let download = try await measure(.download, at: addresses.large, small: addresses.small, ping: ping)
        let upload = try await measure(.upload, at: addresses.upload, small: addresses.small, ping: ping)

        var metrics = download.merging(upload) { $1 }
        metrics[.idleDelay] = MetricResult(
            value: Numbers.newConnectionDelay(tcp: tcp, tls: tls, request: request),
            confidence: nil,
            readings: []
        )
        metrics[.idleTCPHandshake] = MetricResult(value: tcp, confidence: nil, readings: idleTimings.tcp)
        metrics[.idleTLSHandshake] = MetricResult(value: tls, confidence: nil, readings: idleTimings.tls)
        metrics[.idleRequest] = MetricResult(value: request, confidence: nil, readings: idleTimings.newRequest)
        return result(metrics)
    }

    // MARK: Settings

    /// The server's addresses, from its settings file.
    private func fetchAddresses(_ settings: URL) async throws -> ResponsivenessAddresses {
        let connection = makeConnection()
        defer { connection.close() }
        let answer = try await connection.run(.get(settings), keepingBody: true)
        return try ResponsivenessAddresses(settings: answer.body ?? Data())
    }

    // MARK: Load

    /// One direction under load, with pairs of timing requests beside it (draft 5.4).
    ///
    /// Each step from the one in which the speed became stable, the readings of the last steps give a responsiveness.
    /// The direction ends when its responsiveness is stable, or after the most steps, when the result of the last step
    /// is final whether or not the speed became stable.
    ///
    /// - Parameter ping: The idle request, in seconds. It sizes the upload bodies.
    private func measure(
        _ direction: Direction,
        at address: URL,
        small: URL,
        ping: TimeInterval
    ) async throws -> [Metric: MetricResult] {
        let timings = Shared(Timings())
        // The result of each step from the one in which the speed became stable, nil where a step had none.
        let results = Shared<[Reading?]>([])
        return try await load(direction, at: address, ping: ping) { load in
            try await timePairs(direction, small: small, beside: load, into: timings)
        } end: { steps in
            let isLast = steps.count == Settings.maxSteps
            guard steps.stableStep != nil || isLast else { return nil }
            let delays = Numbers.delays(timings.value, stepEnds: steps.ends)
            let responsiveness = Numbers.responsiveness(delays)
            results.modify { $0.append(responsiveness.map { record(direction.responsiveness, $0) }) }
            let isStable = Numbers.responsivenessIsStable(results.value.map { $0?.value })
            guard isStable || isLast else { return nil }

            // The single timing requests of the direction are the readings of the four times.
            let readings = timings.value.until(steps.ends.last!)
            return [
                direction.speed: steps.speed,
                direction.responsiveness: MetricResult(
                    value: responsiveness,
                    confidence: Numbers.responsivenessConfidence(
                        isStable: isStable,
                        speedStableAt: steps.stableStep,
                        steps: steps.count
                    ),
                    readings: results.value.compactMap(\.self)
                ),
                direction.tcpHandshake: MetricResult(value: delays.tcp, confidence: nil, readings: readings.tcp),
                direction.tlsHandshake: MetricResult(value: delays.tls, confidence: nil, readings: readings.tls),
                direction.newConnectionRequest: MetricResult(
                    value: delays.newRequest,
                    confidence: nil,
                    readings: readings.newRequest
                ),
                direction.loadConnectionRequest: MetricResult(
                    value: delays.loadRequest,
                    confidence: nil,
                    readings: readings.loadRequest
                ),
            ]
        }
    }

    /// Pairs of timing requests beside the load (draft 5.3): one on a new connection and one on a connection that
    /// carries the load, which start together.
    ///
    /// After each step, the pairs of the coming step are planned from the newest average: each starts the pair interval
    /// after the one before, or at once when that moment has passed. None start in the first step, before there is an
    /// average, nor while the average is zero.
    private func timePairs(
        _ direction: Direction,
        small: URL,
        beside load: Load,
        into timings: Shared<Timings>
    ) async throws -> Never {
        try await withThrowingDiscardingTaskGroup { pairs in
            var last: ContinuousClock.Instant?
            for await steps in load.steps {
                guard let interval = Numbers.pairInterval(averageSpeed: steps.averages.last!.value) else { continue }
                let stepEnd = load.end(ofStep: steps.count + 1)
                var next = last.map { max($0 + interval, .now) } ?? .now
                while next < stepEnd {
                    let start = next
                    pairs.addTask {
                        try await Task.sleep(until: start, tolerance: .milliseconds(1))
                        async let onNewConnection: Void = timeNewConnection(direction, small, into: timings)
                        async let onLoadConnection: Void = timeLoadConnection(direction, small, of: load, into: timings)
                        _ = await (onNewConnection, onLoadConnection)
                    }
                    last = start
                    next = start + interval
                }
            }
            // The steps end only when the direction does, which cancels this task.
            throw CancellationError()
        }
    }

    /// A timing request on a new connection while the line is loaded. One that fails is left out, as a ping while the
    /// line is busy is in the classic test.
    private func timeNewConnection(_ direction: Direction, _ small: URL, into timings: Shared<Timings>) async {
        guard let answer = try? await requestOnNewConnection(small) else { return }
        record(
            answer,
            as: (tcp: direction.tcpHandshake, tls: direction.tlsHandshake, request: direction.newConnectionRequest),
            into: timings
        )
    }

    /// A timing request on a connection that carries the load, chosen at random (draft 5.3). It keeps URLSession's
    /// default priority: the draft forbids giving it one of its own.
    ///
    /// It counts only when it shared that connection, as a request does over HTTP/2: one that set up a connection of
    /// its own did not wait behind the load. One that fails is left out.
    private func timeLoadConnection(
        _ direction: Direction,
        _ small: URL,
        of load: Load,
        into timings: Shared<Timings>
    ) async {
        guard let connection = load.connections.value.randomElement(),
              let answer = try? await connection.run(.get(small)),
              answer.isReusedConnection,
              let time = answer.time
        else { return }
        let reading = record(direction.loadConnectionRequest, milliseconds: time)
        timings.modify { $0.loadRequest.append(reading) }
    }

    // MARK: Timing requests

    /// A timing request on a new connection: a session of its own, with the test's session settings, for the 1-byte
    /// file.
    private func requestOnNewConnection(_ small: URL) async throws -> Answer {
        let connection = makeConnection()
        defer { connection.close() }
        return try await connection.run(.get(small))
    }

    /// Records a timing request on a new connection: its TCP handshake, its TLS handshake per round trip and the request
    /// itself, as readings of the three metrics, in milliseconds. One whose metrics lack a time gives none of the three.
    private func record(
        _ answer: Answer,
        as metrics: (tcp: Metric, tls: Metric, request: Metric),
        into timings: Shared<Timings>
    ) {
        guard let handshakes = answer.handshakes, let time = answer.time else { return }
        let tcp = record(metrics.tcp, milliseconds: handshakes.tcp)
        let tls = record(metrics.tls, milliseconds: handshakes.tlsPerRoundTrip)
        let request = record(metrics.request, milliseconds: time)
        timings.modify {
            $0.tcp.append(tcp)
            $0.tls.append(tls)
            $0.newRequest.append(request)
        }
    }
}
