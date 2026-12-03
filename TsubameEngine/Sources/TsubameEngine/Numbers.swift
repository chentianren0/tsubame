import Foundation

/// Every rule of the test that is arithmetic or a decision on numbers.
///
/// It knows no clock and no network: the test passes it counts, times and readings, and acts on what it gives back.
enum Numbers {
    // MARK: Speed

    /// The average speed after a step, in megabits per second (draft 5.4).
    ///
    /// The body bytes moved in the newest steps that an average covers, divided by the time of that many steps. In the
    /// first steps fewer steps have passed, and their bytes are still divided by the whole time, as the draft does. A
    /// megabit is 1,000,000 bits.
    static func averageSpeed(bytesPerStep: [Int64]) -> Double {
        let bytes = bytesPerStep.suffix(Settings.averagedSteps).reduce(0, +)
        let seconds = Double(Settings.averagedSteps) * (Settings.step / .seconds(1))
        return Double(bytes) * 8 / seconds / 1_000_000
    }

    /// Whether a speed is stable: the newest averages vary by less than the tolerance (draft 5.4).
    ///
    /// Only averages over a whole window count, so the newest ones all do from the seventh step on. The first averages
    /// cover fewer steps: had every byte arrived in the first step, they would be equal without the line being steady.
    static func isStable(_ averages: [Double]) -> Bool {
        averages.count >= 2 * Settings.averagedSteps - 1 && variesLittle(averages.suffix(Settings.averagedSteps))
    }

    /// How sure a speed is (draft 5.4.1): high when it became stable, medium when as many steps ran as an average
    /// covers, low otherwise.
    static func confidence(isStable: Bool, steps: Int) -> Confidence {
        if isStable {
            .high
        } else if steps >= Settings.averagedSteps {
            .medium
        } else {
            .low
        }
    }

    // MARK: Readings

    /// The mean of readings after dropping the slowest 5% (draft 5.3.1): of n readings, the ⌊n/20⌋ largest. Nil when
    /// there is no reading.
    static func trimmedMean(_ readings: [Double]) -> Double? {
        guard !readings.isEmpty else { return nil }
        let dropped = readings.count * (100 - Settings.trimmedMeanPercentage) / 100
        let kept = readings.sorted().dropLast(dropped)
        return kept.reduce(0, +) / Double(kept.count)
    }

    /// The trimmed mean of the readings that finished in a direction's last steps, as many as an average covers.
    ///
    /// `stepEnds` holds the moment the direction began, then the moment each of its steps ended, in seconds from the
    /// start of the test. A reading belongs to the step in which it finished. Nil when no reading finished in those
    /// steps.
    static func trimmedMean(_ readings: [Reading], inLastStepsOf stepEnds: [TimeInterval]) -> Double? {
        guard let end = stepEnds.last else { return nil }
        let start = stepEnds[max(0, stepEnds.count - 1 - Settings.averagedSteps)]
        return trimmedMean(readings.filter { $0.time > start && $0.time <= end }.map(\.value))
    }

    /// Jitter: the mean of the differences between one reading and the next, each taken without its sign. RFC 4689
    /// (section 3.2.5) defines jitter so for two consecutive packets; this is its mean over the readings, in their
    /// order. Nil with fewer than two readings.
    static func jitter(_ readings: [Double]) -> Double? {
        guard readings.count >= 2 else { return nil }
        let differences = zip(readings, readings.dropFirst()).map { abs($1 - $0) }
        return differences.reduce(0, +) / Double(differences.count)
    }

    // MARK: Upload

    /// The size of a connection's next upload body, in bytes.
    ///
    /// It is sized so that its request takes the body time plus the ping, at the rate of the request before it: the
    /// bytes that request sent, divided by its time. It is at most twice the body before it, so that one body that went
    /// fast cannot start one too large to end in time, and it stays between the smallest and the largest body. Without
    /// a time for the request before, the size stays as it was.
    ///
    /// - Parameters:
    ///   - size: The size of the body before.
    ///   - sent: The bytes that its request sent.
    ///   - time: The time of its request, in seconds.
    ///   - ping: The ping measured before the load, in seconds. A request waits about one round trip for its answer;
    ///     without the ping, a long path would hold every body at the smallest size.
    static func nextUploadBody(after size: Int, sent: Int64, time: TimeInterval?, ping: TimeInterval) -> Int {
        guard let time, time > 0 else { return size }
        let sized = Double(sent) / time * (Settings.uploadBodyTime + ping)
        let next = min(sized, Double(2 * size), Double(Settings.largestUploadBody))
        return max(Int(next), Settings.smallestUploadBody)
    }

    // MARK: Responsiveness

    /// The time from the start of one pair of timing requests to the start of the next (draft 5.3), or nil at a speed
    /// of zero, when there may be none.
    ///
    /// It keeps to the draft's limit of timing requests a second, and is longer when that is needed to keep the pairs
    /// within their share of the newest average speed: the time that a pair's bytes take at that share.
    ///
    /// - Parameter averageSpeed: The newest average speed, in megabits per second.
    static func pairInterval(averageSpeed: Double) -> Duration? {
        guard averageSpeed > 0 else { return nil }
        let shortest = Settings.step / (Settings.maxTimingRequestsPerSecond / 2)
        let bits = Double(Settings.newConnectionRequestBytes + Settings.loadConnectionRequestBytes) * 8
        let seconds = bits / (Settings.timingShare * averageSpeed * 1_000_000)
        return max(shortest, .seconds(seconds))
    }

    /// The trimmed means of the four sets of times that finished in a direction's last steps (draft 5.3.1).
    static func delays(_ timings: Timings, stepEnds: [TimeInterval]) -> Delays {
        Delays(
            tcp: trimmedMean(timings.tcp, inLastStepsOf: stepEnds),
            tls: trimmedMean(timings.tls, inLastStepsOf: stepEnds),
            newRequest: trimmedMean(timings.newRequest, inLastStepsOf: stepEnds),
            loadRequest: trimmedMean(timings.loadRequest, inLastStepsOf: stepEnds)
        )
    }

    /// The delay of a new connection, in milliseconds: the mean of its TCP handshake, its TLS handshake per round trip
    /// and its request (draft 5.3.1), leaving out a handshake under 1 ms and a request of zero. Before any load, it is
    /// the idle delay.
    ///
    /// URLSession gives the handshakes in whole milliseconds, so most handshakes shorter than that read 0 and a few
    /// read 1, and a trimmed mean under 1 ms says only that they were shorter than its clock shows. That happens with a
    /// relay or a proxy on the device that answers the TCP handshake itself. Apple's tool reads such a handshake as 0
    /// and leaves a zero out; averaged in, it would pull the delay down by a third. The request is timed to the
    /// microsecond, so only a zero is left out.
    ///
    /// Nil when one of the three has no reading, and when all three are left out, which leaves no time that was
    /// measured: a delay of 0 ms would read as a perfect line and double the responsiveness it goes into.
    static func newConnectionDelay(tcp: Double?, tls: Double?, request: Double?) -> Double? {
        guard let tcp, let tls, let request else { return nil }
        let measured = [tcp, tls].filter(isTimed(handshake:)) + [request].filter(isTimed(request:))
        guard !measured.isEmpty else { return nil }
        return measured.reduce(0, +) / Double(measured.count)
    }

    /// Whether a handshake's trimmed mean is a time the system measured: 1 ms or more (see `newConnectionDelay`).
    static func isTimed(handshake: Double) -> Bool {
        handshake >= 1
    }

    /// Whether a request's trimmed mean is a time the system measured: any but zero (see `newConnectionDelay`).
    static func isTimed(request: Double) -> Bool {
        request != 0
    }

    /// The responsiveness, in round trips per minute: the round trips a minute at the mean of the delay on new
    /// connections and the delay on load connections. Nil when one of the two delays is missing: when one of the four
    /// sets has no reading, or all three times of new connections are left out.
    ///
    /// This is how Apple's tool combines the two delays. The draft takes the mean of two RPM figures instead (5.3.1),
    /// which the fast part carries when requests on load connections are much slower; so combined, the milliseconds
    /// shown are a delay that was measured.
    static func responsiveness(_ delays: Delays) -> Double? {
        guard let newConnection = newConnectionDelay(tcp: delays.tcp, tls: delays.tls, request: delays.newRequest),
              let loadConnection = delays.loadRequest
        else { return nil }
        return 60_000 / ((newConnection + loadConnection) / 2)
    }

    /// Whether a responsiveness is final by being stable (draft 5.4): the results of the newest steps vary by less than
    /// the tolerance. A step without a result is not stable.
    ///
    /// - Parameter results: The result of each step from the one in which the speed became stable, nil where a step
    ///   had none.
    static func responsivenessIsStable(_ results: [Double?]) -> Bool {
        let window = results.suffix(Settings.averagedSteps).compactMap(\.self)
        return window.count == Settings.averagedSteps && variesLittle(window)
    }

    /// How sure a responsiveness is (draft 5.4.1): high when it became stable, medium when as many steps as an average
    /// covers ran from the one in which the speed became stable, that one included, low otherwise.
    ///
    /// - Parameters:
    ///   - speedStableAt: The step in which the speed became stable, counted from 1, or nil when it did not.
    ///   - steps: The steps the direction ran.
    static func responsivenessConfidence(isStable: Bool, speedStableAt: Int?, steps: Int) -> Confidence {
        confidence(isStable: isStable, steps: speedStableAt.map { steps - $0 + 1 } ?? 0)
    }

    // MARK: Stability

    /// Whether values vary by less than the tolerance, as a share of the newest (draft 5.4). Their standard deviation
    /// divides by their number.
    private static func variesLittle(_ values: some BidirectionalCollection<Double>) -> Bool {
        guard let newest = values.last else { return false }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)
        return variance.squareRoot() < Settings.stabilityTolerance * newest
    }
}

extension Metric {
    /// Whether a value of a time behind a new connection's delay is too short for the system to have timed, so that the
    /// delay leaves it out (`Numbers.newConnectionDelay`): a handshake under 1 ms, or a request of zero. A result can
    /// say so beside the delay.
    public func isUntimed(_ value: Double) -> Bool {
        switch self {
        case .downloadTCPHandshake, .downloadTLSHandshake, .uploadTCPHandshake, .uploadTLSHandshake,
             .idleTCPHandshake, .idleTLSHandshake:
            !Numbers.isTimed(handshake: value)
        case .downloadNewConnectionRequest, .uploadNewConnectionRequest, .idleRequest:
            !Numbers.isTimed(request: value)
        case .downloadSpeed, .uploadSpeed, .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadResponsiveness, .downloadLoadConnectionRequest, .uploadResponsiveness,
             .uploadLoadConnectionRequest, .idleDelay:
            false
        }
    }
}

/// The times that timing requests measured, in milliseconds, each a reading at the moment its request finished.
struct Timings: Sendable {
    /// The TCP handshakes of new connections.
    var tcp: [Reading] = []
    /// The TLS handshakes of new connections, each divided by its number of round trips.
    var tls: [Reading] = []
    /// The requests on new connections.
    var newRequest: [Reading] = []
    /// The requests on connections that carry the load.
    var loadRequest: [Reading] = []

    /// The timings that finished by a moment, in seconds from the start of the test.
    func until(_ time: TimeInterval) -> Timings {
        let upTo = { (readings: [Reading]) in readings.filter { $0.time <= time } }
        return Timings(tcp: upTo(tcp), tls: upTo(tls), newRequest: upTo(newRequest), loadRequest: upTo(loadRequest))
    }
}

/// The trimmed means of the four sets of times behind a responsiveness (draft 5.3.1), in milliseconds. Each is nil
/// when its set has no reading.
struct Delays: Sendable, Equatable {
    var tcp: Double?
    var tls: Double?
    var newRequest: Double?
    var loadRequest: Double?
}
