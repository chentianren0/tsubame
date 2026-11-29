import Foundation

/// Every rule of the test that is arithmetic or a decision on numbers.
///
/// It knows no clock and no network: the test passes it counts, times and readings, and acts on what it gives back.
enum Numbers {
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

    /// Whether a speed is stable: the newest averages vary by less than the tolerance, as a share of the newest
    /// (draft 5.4). Their standard deviation divides by their number.
    ///
    /// Only averages over a whole window count, so the newest ones all do from the seventh step on. The first averages
    /// cover fewer steps: had every byte arrived in the first step, they would be equal without the line being steady.
    static func isStable(_ averages: [Double]) -> Bool {
        guard averages.count >= 2 * Settings.averagedSteps - 1, let newest = averages.last else { return false }
        let window = averages.suffix(Settings.averagedSteps)
        let mean = window.reduce(0, +) / Double(window.count)
        let variance = window.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(window.count)
        return variance.squareRoot() < Settings.stabilityTolerance * newest
    }

    /// Whether the line went quiet: the newest steps that an average covers, every one of them, counted nothing. A
    /// speed of zero is then no result: the line could not be reached. Before as many steps have passed, it is too early
    /// to tell.
    static func isQuiet(bytesPerStep: [Int64]) -> Bool {
        bytesPerStep.count >= Settings.averagedSteps && bytesPerStep.suffix(Settings.averagedSteps).allSatisfy { $0 == 0 }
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

    /// The mean of readings after dropping the slowest 5% (draft 5.3.1): of n readings, the ⌊n/20⌋ largest. Nil when
    /// there is no reading.
    static func trimmedMean(_ readings: [Double]) -> Double? {
        guard !readings.isEmpty else { return nil }
        let dropped = readings.count * (100 - Settings.trimmedMeanPercentage) / 100
        let kept = readings.sorted().dropLast(dropped)
        return kept.reduce(0, +) / Double(kept.count)
    }

    /// Jitter: the mean of the differences between one reading and the next, each taken without its sign. RFC 4689
    /// (section 3.2.5) defines jitter so for two consecutive packets; this is its mean over the readings, in their
    /// order. Nil with fewer than two readings.
    static func jitter(_ readings: [Double]) -> Double? {
        guard readings.count >= 2 else { return nil }
        let differences = zip(readings, readings.dropFirst()).map { abs($1 - $0) }
        return differences.reduce(0, +) / Double(differences.count)
    }

    /// Ping while the line is busy: the trimmed mean of the readings that finished in the direction's last steps, as
    /// many as an average covers.
    ///
    /// `stepEnds` holds the moment the direction began, then the moment each of its steps ended, in seconds from the
    /// start of the test. A reading belongs to the step in which it finished. Nil when no reading finished in those
    /// steps.
    static func busyPing(_ readings: [Reading], stepEnds: [TimeInterval]) -> Double? {
        guard let end = stepEnds.last else { return nil }
        let start = stepEnds[max(0, stepEnds.count - 1 - Settings.averagedSteps)]
        return trimmedMean(readings.filter { $0.time > start && $0.time <= end }.map(\.value))
    }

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
}
