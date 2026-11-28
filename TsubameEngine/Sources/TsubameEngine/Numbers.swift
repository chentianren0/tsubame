import Foundation

// The numbers: every rule of the engine that is arithmetic or a decision on numbers.
//
// They know no clock and no network. The test passes them what it counted and what it timed, with the times as
// plain numbers, and they give back the averages, the decisions and the values of the result
// (`draft-ietf-ippm-responsiveness`, sections 5.3.1, 5.4 and 5.4.1).

/// The speed of one direction, worked out step by step (draft 5.4).
struct Speed {
    /// The bytes moved by the end of each step, all load connections together.
    private var totals: [Int64] = []
    /// The average rate of each step, in megabits per second, at the time the step ended.
    private(set) var readings: [Reading] = []

    /// Adds a step: the body bytes that each load connection has moved so far, and the time at the end of the step.
    /// Returns the step's average rate.
    mutating func addStep(moved: [Int64], at time: TimeInterval) -> Reading {
        let total = moved.reduce(0, +)
        // The bytes of this step and the 3 before it, divided by 4 steps, in the first 3 steps too (draft 5.4).
        let before = totals.count >= Settings.averagedSteps ? totals[totals.count - Settings.averagedSteps] : 0
        totals.append(total)
        let average = megabitsPerSecond(total - before, in: Settings.step * Settings.averagedSteps)
        let reading = Reading(time: time, value: average)
        readings.append(reading)
        return reading
    }

    /// Whether the speed is stable: its last 4 averages vary by less than 5% of the newest.
    var isStable: Bool {
        TsubameEngine.isStable(readings.map(\.value))
    }

    /// The speed: the newest average. A direction that moved no bytes at all has none, and the test then fails.
    var value: Double? {
        guard let total = totals.last, total > 0 else { return nil }
        return readings.last?.value
    }

    /// The speed as the result keeps it: its value, how sure it is, and the average of each step.
    var result: MetricResult {
        MetricResult(value: value, confidence: Confidence(stable: isStable, steps: readings.count), readings: readings)
    }
}

/// The size of the next upload body: one whose request takes a quarter of a second plus the ping, at the rate at
/// which the last request sent its body; at most twice the last body; and between 16 KiB and 20 MiB, to the nearest
/// byte.
///
/// A request waits about a ping for its answer, so a quarter of a second alone would leave a long path too little
/// time to send in. Doubling at most, one body that went fast, as through a buffer on the path, cannot start a body
/// too large to end in time.
///
/// - Parameters:
///   - size: The last body's size, in bytes.
///   - sent: The bytes that the last request sent: nothing, when a server answered before the body started.
///   - time: What the last request took: from sending it to the later of the end of sending and the end of its answer.
///   - ping: The ping measured before the load, or zero when there is none.
func nextUploadBodySize(after size: Int, sent: Int64, took time: Duration, ping: Duration) -> Int {
    // A request that took no time at all would allow any size; it is held to twice the last.
    let atLastRate = time > .zero ? Double(sent) * ((Settings.uploadBodyTime + ping) / time) : .infinity
    let next = min(atLastRate, 2 * Double(size))
    return Int(min(max(next, Double(Settings.smallestUploadBody)), Double(Settings.largestUploadBody)).rounded())
}

/// A rate in megabits per second, where a megabit is 1,000,000 bits.
func megabitsPerSecond(_ bytes: Int64, in duration: Duration) -> Double {
    Double(bytes) * 8 / 1_000_000 / (duration / .seconds(1))
}

/// Whether a series of averages is stable: its last 4 vary by less than 5% of the newest, their standard deviation
/// dividing by 4 (draft 5.4). Fewer than 4 are never stable.
func isStable(_ averages: [Double]) -> Bool {
    let last = averages.suffix(Settings.averagedSteps)
    guard last.count == Settings.averagedSteps, let newest = last.last else { return false }
    let mean = last.reduce(0, +) / Double(last.count)
    let variance = last.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(last.count)
    return variance.squareRoot() < Settings.stabilityTolerance * newest
}

extension Confidence {
    /// How sure a number is (draft 5.4.1): high when it became stable, medium when at least 4 steps ran without it
    /// becoming stable, low otherwise.
    init(stable: Bool, steps: Int) {
        self = if stable { .high } else if steps >= Settings.averagedSteps { .medium } else { .low }
    }
}

/// The mean of readings after dropping the slowest 5%: of n readings, the slowest ⌊n/20⌋ (draft 5.3.1).
/// There is none without readings.
func trimmedMean(of readings: [Reading]) -> Double? {
    guard !readings.isEmpty else { return nil }
    let kept = readings.map(\.value).sorted().dropLast(readings.count * Settings.droppedPercentage / 100)
    return kept.reduce(0, +) / Double(kept.count)
}

/// Jitter: the mean of the differences between one reading and the next, each without its sign.
/// RFC 4689 (section 3.2.5) defines jitter this way for two consecutive packets; this is its mean over the readings.
/// There is none with fewer than two readings.
func jitter(of readings: [Reading]) -> Double? {
    guard readings.count > 1 else { return nil }
    let differences = zip(readings, readings.dropFirst()).map { abs($1.value - $0.value) }
    return differences.reduce(0, +) / Double(differences.count)
}

/// The readings of the last 4 steps up to a time: those that finished after it less 4 seconds, and not after it.
/// A reading belongs to the second in which it finished.
func lastSteps(of readings: [Reading], upTo time: TimeInterval) -> [Reading] {
    let span = Settings.step * Settings.averagedSteps / .seconds(1)
    return readings.filter { $0.time > time - span && $0.time <= time }
}
