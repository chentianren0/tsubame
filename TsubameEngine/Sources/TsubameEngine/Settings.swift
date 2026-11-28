import Foundation

/// The engine's settings, in one place, so that they can be changed in code (spec 3.1).
///
/// Where a setting is one of the draft's, its name in the draft's Table 1 is given
/// (`draft-ietf-ippm-responsiveness`, section 5.2). The others keep the draft's values.
enum Settings {
    /// One step: each step a direction adds a load connection and works out its average rate.
    /// Apple's 1 second, in place of the draft's 5 (ID).
    static let step = Duration.seconds(1)

    /// The steps that an average covers, and the averages that must agree for a speed to be stable (MAD).
    static let averagedSteps = 4

    /// A speed is stable when the standard deviation of its last averages is less than this share of the newest (SDT).
    static let stabilityTolerance = 0.05

    /// The share of readings, in percent, that is dropped before a mean is taken: the slowest (100% − TMP).
    static let droppedPercentage = 5

    /// The most load connections in one direction (MNP).
    static let maximumLoadConnections = 16

    /// The most steps in one direction: a test stops after about 20 seconds for each direction (spec 3.1).
    static let maximumSteps = 20

    /// The pings before any load.
    static let pings = 20

    /// The shortest time from the start of one ping to the start of the next while the line is busy.
    static let busyPingInterval = Duration.milliseconds(100)

    /// The time, beyond the ping, that an upload body's request is sized to take at the rate of the request before it.
    static let uploadBodyTime = Duration.milliseconds(250)

    /// The smallest upload body, and a connection's first: 16 KiB.
    static let smallestUploadBody = 16 * 1024

    /// The largest upload body: 20 MiB, which servers set up as LibreSpeed and OpenSpeedTest document accept.
    static let largestUploadBody = 20 * 1024 * 1024

    /// How long the request that checks a server may wait for connectivity, in seconds: long enough to answer
    /// the system's Local Network question (TN3179).
    static let connectivityWait: TimeInterval = 15
}
