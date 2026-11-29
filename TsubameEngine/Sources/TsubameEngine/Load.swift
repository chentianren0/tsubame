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
    /// The average speed after each step, in megabits per second.
    var averages: [Reading] = []
    /// The moment the direction began, then the moment each of its steps ended, in seconds from the start of the test.
    var ends: [TimeInterval]
    /// The step in which the speed became stable, counted from 1, or nil while it has not. Once stable, a speed is not
    /// judged again (draft 5.4).
    var stableStep: Int?

    /// The number of steps taken.
    var count: Int { averages.count }

    /// The speed as the result keeps it: the newest average, how sure it is (draft 5.4.1), and the average of each
    /// step as its readings.
    var speed: MetricResult {
        MetricResult(
            value: averages.last?.value,
            confidence: Numbers.confidence(isStable: stableStep != nil, steps: count),
            readings: averages
        )
    }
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
    /// It starts with one connection and adds one each step until the speed is stable, up to the most. Each step, it
    /// adds up the body bytes that the load moved and takes the average speed, and the test says whether the direction
    /// ends there. Beside the load runs what the test gives. A load request that fails ends the test with its failure
    /// (draft 5.4).
    ///
    /// - Parameters:
    ///   - address: Where the load goes: the download's address or the upload's.
    ///   - ping: The ping measured before the load, in seconds. It sizes the upload bodies.
    ///   - beside: What runs beside the load, until the direction ends.
    ///   - end: After each step, nil while the direction goes on, or the numbers with which it ends.
    func load(
        _ direction: Direction,
        at address: URL,
        ping: TimeInterval,
        beside: @escaping @Sendable (Load) async throws -> Never,
        end: @escaping @Sendable (Steps) -> [Metric: MetricResult]?
    ) async throws -> [Metric: MetricResult] {
        let (steps, stepTaken) = AsyncStream.makeStream(of: Steps.self)
        // The steps once more, for adding connections: a stream has one reader, and `load.steps` is for what runs
        // beside.
        let (connectionSteps, connectionStepTaken) = AsyncStream.makeStream(of: Steps.self)
        let load = Load(begin: .now, connections: Shared([]), steps: steps)
        let moved = Shared<Int64>(0)
        return try await withThrowingTaskGroup(of: [Metric: MetricResult].self) { group in
            group.addTask {
                try await carry(direction, at: address, ping: ping, on: load, after: connectionSteps, counting: moved)
            }
            group.addTask { try await beside(load) }
            group.addTask {
                try await takeSteps(direction, of: load, moved: moved, end: end) { steps in
                    stepTaken.yield(steps)
                    connectionStepTaken.yield(steps)
                }
            }
            // The steps are the one task that ends without failing; every other one ends only by failing.
            let metrics = try await group.next()!
            group.cancelAll()
            return metrics
        }
    }

    /// The connections that carry the load: the first at once, then one more after each step until the speed is
    /// stable, up to the most. Each runs until the direction ends.
    ///
    /// None is added once the speed is stable, as Apple's tool does, though the draft adds one each step until the
    /// direction ends (5.4). A connection added while responsiveness is measured adds data waiting in the line's queue,
    /// so that each step's responsiveness reads lower than the one before and seldom becomes stable. The classic test
    /// ends a direction in the step in which its speed became stable, so there it changes nothing.
    ///
    /// - Parameter steps: Each step that the direction goes on after.
    private func carry(
        _ direction: Direction,
        at address: URL,
        ping: TimeInterval,
        on load: Load,
        after steps: AsyncStream<Steps>,
        counting moved: Shared<Int64>
    ) async throws -> Never {
        // Every upload body is a slice of this one: the system then sets its length, and nothing is copied. Its content
        // is irrelevant (draft 7).
        let payload = direction == .upload ? Data(count: Settings.largestUploadBody) : Data()
        try await withThrowingDiscardingTaskGroup { connections in
            var steps = steps.makeAsyncIterator()
            for index in 0..<Settings.maxConnections {
                if index > 0 {
                    guard let taken = await steps.next(), taken.stableStep == nil else { break }
                }
                connections.addTask {
                    let connection = makeConnection()
                    defer { connection.close() }
                    load.connections.modify { $0.append(connection) }
                    switch direction {
                    case .download: try await carryDownload(address, on: connection, counting: moved)
                    case .upload: try await carryUpload(address, payload, on: connection, counting: moved, ping: ping)
                    }
                }
            }
        }
        // The connections end only by failing, or when the direction does, which cancels this task.
        throw CancellationError()
    }

    /// Each step, the body bytes moved since the step before and the average speed, until the test ends the direction.
    /// Its numbers are those taken at that moment: what arrives later counts nothing.
    private func takeSteps(
        _ direction: Direction,
        of load: Load,
        moved: Shared<Int64>,
        end: @Sendable (Steps) -> [Metric: MetricResult]?,
        stepTaken: @Sendable (Steps) -> Void
    ) async throws -> [Metric: MetricResult] {
        var steps = Steps(ends: [(load.begin - start) / .seconds(1)])
        var bytesPerStep: [Int64] = []
        var counted: Int64 = 0
        while true {
            // A tight tolerance, because an average divides by the steps' whole time: with the system's own leeway a
            // step ended up to 55 ms late, and a window of 4.05 seconds read 1.25% high.
            try await Task.sleep(until: load.end(ofStep: steps.count + 1), tolerance: .milliseconds(1))
            let total = moved.value
            bytesPerStep.append(total - counted)
            counted = total
            let average = record(direction.speed, Numbers.averageSpeed(bytesPerStep: bytesPerStep))
            steps.averages.append(average)
            steps.ends.append(average.time)
            if steps.stableStep == nil, Numbers.isStable(steps.averages.map(\.value)) {
                steps.stableStep = steps.count
            }

            guard let metrics = end(steps) else {
                stepTaken(steps)
                continue
            }
            // A speed of zero is no result: the line went dead, as it can while the interface stays up, or it never
            // carried anything. A stable speed is never zero, so this is a direction that ran all its steps. While a
            // direction still adds connections, nothing in the count tells a dead line from a slow upload, whose 16 KiB
            // bodies may not end for seconds; at its end, they have.
            guard average.value > 0 else { throw TestFailure.unreachable }
            return metrics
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

    /// A connection that carries the upload: one request after another, each body sized from the request before.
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
}
