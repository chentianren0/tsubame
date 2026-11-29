import Foundation

/// A direction of the load. A test measures download first, then upload.
enum Direction: Sendable {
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

    var responsiveness: Metric {
        switch self {
        case .download: .downloadResponsiveness
        case .upload: .uploadResponsiveness
        }
    }

    var tcpHandshake: Metric {
        switch self {
        case .download: .downloadTCPHandshake
        case .upload: .uploadTCPHandshake
        }
    }

    var tlsHandshake: Metric {
        switch self {
        case .download: .downloadTLSHandshake
        case .upload: .uploadTLSHandshake
        }
    }

    var newConnectionRequest: Metric {
        switch self {
        case .download: .downloadNewConnectionRequest
        case .upload: .uploadNewConnectionRequest
        }
    }

    var loadConnectionRequest: Metric {
        switch self {
        case .download: .downloadLoadConnectionRequest
        case .upload: .uploadLoadConnectionRequest
        }
    }
}

/// What the steps of a direction measured so far. The test reads it after each step.
struct Steps: Sendable {
    /// Whether the count is of the bytes URLSession has taken to send, not of bytes known to have arrived: the
    /// Responsiveness test's endless upload. Such a count can stand still for seconds on a line that carries data, while
    /// bytes taken before drain from the buffers ahead of the line.
    let countsBytesTaken: Bool
    /// The body bytes moved in each step.
    var bytesPerStep: [Int64] = []
    /// The average speed after each step, in megabits per second.
    var averages: [Reading] = []
    /// The moment the direction began, then the moment each of its steps ended, in seconds from the start of the test.
    var ends: [TimeInterval]
    /// The step in which the speed became stable, counted from 1, or nil while it has not. Once stable, a speed is not
    /// judged again (draft 5.4).
    var stableStep: Int?

    /// The number of steps taken.
    var count: Int { averages.count }

    /// The speed as the result keeps it: its value, how sure it is (draft 5.4.1), and the average of each step as its
    /// readings.
    ///
    /// Its value is the newest average. A count of bytes taken, once its speed is stable, gives the average since 4
    /// seconds before it became stable instead, as Apple's tool forms its upload speed: its newest averages can fall to
    /// zero on a line that carries data.
    var speed: MetricResult {
        let value = if countsBytesTaken, let stableStep {
            Numbers.averageSpeed(bytesPerStep: bytesPerStep, sinceStable: stableStep)
        } else {
            averages.last?.value
        }
        return MetricResult(
            value: value,
            confidence: Numbers.confidence(isStable: stableStep != nil, steps: count),
            readings: averages
        )
    }
}

/// How a test's connections send the upload, and what of it counts as moved. Each test uploads one way.
enum Upload: Sendable {
    /// One body after another on each connection, each counted when the server has answered it: the classic test's
    /// upload (issue 23), which counts exactly. The bodies are sized from the ping measured before the load, in seconds.
    case inBodies(ping: TimeInterval)
    /// One endless body on each connection, counted as URLSession reports it sent: the Responsiveness test's upload,
    /// which is sent and counted as Apple's tool does, and whose speed is formed as that tool forms it (issue 46).
    case endless
}

/// A direction's load, as what runs beside it sees it.
struct Load: Sendable {
    /// The moment the direction began.
    let begin: ContinuousClock.Instant
    /// The connections that carry the load, in the order they started.
    let connections: Shared<[Connection]>
    /// The steps, each as it is taken.
    let steps: AsyncStream<Steps>

    /// The moment a step ends, counted from 1.
    func end(ofStep step: Int) -> ContinuousClock.Instant {
        begin + Settings.step * step
    }
}

extension TestRun {
    /// One direction under load (draft 5.4), as both tests run it.
    ///
    /// It starts with one connection and adds one after each step until the speed is stable, up to the most. Each step,
    /// it adds up the body bytes that the load moved and takes the average speed, and the test says whether the
    /// direction ends there. Beside the load runs what the test gives. A load request that fails ends the test at once
    /// with its failure (draft 5.4).
    ///
    /// No connection is added once the speed is stable, as Apple's tool does, though the draft adds one each step until
    /// the direction ends (5.4): a connection added while responsiveness is measured adds data waiting in the line's
    /// queue, so that each step's responsiveness reads lower than the one before and seldom becomes stable. The classic
    /// test ends a direction in the step in which its speed became stable, so there it changes nothing.
    ///
    /// - Parameters:
    ///   - address: Where the load goes: the download's address or the upload's.
    ///   - upload: How the test uploads. The download does not use it.
    ///   - beside: What runs beside the load, until the direction ends.
    ///   - end: After each step, nil while the direction goes on, or the numbers with which it ends.
    func load(
        _ direction: Direction,
        at address: URL,
        upload: Upload,
        beside: @escaping @Sendable (Load) async throws -> Never,
        end: @escaping @Sendable (Steps) -> [Metric: MetricResult]?
    ) async throws -> [Metric: MetricResult] {
        let (stepStream, stepTaken) = AsyncStream.makeStream(of: Steps.self)
        let load = Load(begin: .now, connections: Shared([]), steps: stepStream)
        let moved = Shared<Int64>(0)
        // Every upload body is a slice of this one: the system then sets its length, and nothing is copied. Its content
        // is irrelevant (draft 7).
        let payload = if direction == .upload, case .inBodies = upload {
            Data(count: Settings.largestUploadBody)
        } else {
            Data()
        }
        let countsBytesTaken = if direction == .upload, case .endless = upload { true } else { false }
        return try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await beside(load) }
            var steps = Steps(countsBytesTaken: countsBytesTaken, ends: [(load.begin - start) / .seconds(1)])
            var counted: Int64 = 0
            while true {
                if steps.stableStep == nil, steps.count < Settings.maxConnections {
                    group.addTask {
                        let connection = makeConnection()
                        defer { connection.close() }
                        load.connections.modify { $0.append(connection) }
                        switch (direction, upload) {
                        case (.download, _): try await carryDownload(address, on: connection, counting: moved)
                        case (.upload, .inBodies(let ping)):
                            try await carryUpload(address, payload, on: connection, counting: moved, ping: ping)
                        case (.upload, .endless): try await carryEndlessUpload(address, on: connection, counting: moved)
                        }
                    }
                }

                // A tight tolerance, because an average divides by the steps' whole time: with the system's own
                // leeway a step ended up to 55 ms late, and a window of 4.05 seconds read 1.25% high.
                let stepEnd = load.end(ofStep: steps.count + 1)
                group.addTask { try await Task.sleep(until: stepEnd, tolerance: .milliseconds(1)) }
                // The step's end is the one task that ends without failing. Every other one ends only by failing, and
                // its failure ends the test here, at once.
                _ = try await group.next()

                // The numbers of the step are those taken at its end: what arrives later counts nothing.
                let total = moved.value
                steps.bytesPerStep.append(total - counted)
                counted = total
                let average = record(direction.speed, Numbers.averageSpeed(bytesPerStep: steps.bytesPerStep))
                steps.averages.append(average)
                steps.ends.append(average.time)
                if steps.stableStep == nil, Numbers.isStable(steps.averages.map(\.value)) {
                    steps.stableStep = steps.count
                }

                guard let metrics = end(steps) else {
                    stepTaken.yield(steps)
                    continue
                }
                // A speed of zero is no result: the line went dead, as it can while the interface stays up, or it
                // never carried anything. A stable speed is never zero, so this is a direction that ran all its steps.
                // While a direction still adds connections, nothing in the count tells a dead line from a slow upload,
                // whose 16 KiB bodies may not end for seconds; at its end, they have. A count of bytes taken proves
                // nothing by a zero; there a dead line fails the endless requests at URLSession's timeout.
                guard steps.countsBytesTaken || average.value > 0 else { throw TestFailure.unreachable }
                group.cancelAll()
                return metrics
            }
        }
    }

    /// A connection that carries the download: one request after another, its body bytes counted as they arrive. A
    /// request that ends without any body bytes has failed.
    private func carryDownload(_ address: URL, on connection: Connection, counting moved: Shared<Int64>) async throws
        -> Never {
        while true {
            let answer = try await connection.run(.download(address, counting: moved))
            guard answer.bytesReceived > 0 else { throw TestFailure.wrongAnswer }
        }
    }

    /// A connection that carries the classic test's upload: one request after another, each body sized from the request
    /// before.
    ///
    /// A request counts what it sent when it ends with a 2xx answer, because only then is it known to have arrived:
    /// URLSession counts upload bytes when it takes them, well before they leave the device (spec 6). It counts at
    /// most its body, so that a body sent again counts once.
    ///
    /// - Parameter ping: The ping measured before the load, in seconds.
    private func carryUpload(
        _ address: URL,
        _ payload: Data,
        on connection: Connection,
        counting moved: Shared<Int64>,
        ping: TimeInterval
    ) async throws -> Never {
        var size = Settings.smallestUploadBody
        while true {
            let answer = try await connection.run(.post(address, body: payload.prefix(size)))
            let sent = min(answer.bytesSent, Int64(size))
            moved.modify { $0 += sent }
            size = Numbers.nextUploadBody(after: size, sent: sent, time: answer.time, ping: ping)
        }
    }

    /// A connection that carries the Responsiveness test's upload, as Apple's tool does: one POST whose body does not end
    /// within a test, its body bytes counted as URLSession reports them sent. Should the server answer it all the same,
    /// another starts, as the download does. One that ends without sending any body bytes has failed.
    ///
    /// URLSession counts a byte when it takes it, not when it arrives (spec 6), so this count runs ahead of the line by
    /// what waits in the device and on the way. Each connection added adds to that, so the speed reads high while
    /// connections are added, most on a slow line and on a line with a deep queue. Apple's tool reads as high.
    private func carryEndlessUpload(_ address: URL, on connection: Connection, counting moved: Shared<Int64>)
        async throws -> Never {
        while true {
            let answer = try await connection.run(.endlessPost(address, counting: moved))
            guard answer.bytesSent > 0 else { throw TestFailure.wrongAnswer }
        }
    }
}
