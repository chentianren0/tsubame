import Foundation

/// The settings of the test's method, in one place so that they can be changed in code (spec 3.1).
///
/// Those named after the IETF draft keep the draft's values (`draft-ietf-ippm-responsiveness`, Table 1), except the
/// length of a step: 1 second in place of the draft's 5 (spec 3.1). The draft's INP and INC are 1: a direction starts
/// with one connection and adds one each step, here until its speed is stable, as Apple's tool does.
enum Settings {
    /// The length of a step: the draft's interval duration (ID).
    static let step = Duration.seconds(1)
    /// The number of steps an average speed covers: the draft's moving average distance (MAD). Stability and how sure
    /// a speed is are judged over as many averages.
    static let averagedSteps = 4
    /// How much the newest averages may vary, as a share of the newest, for a speed to be stable: the draft's standard
    /// deviation tolerance (SDT).
    static let stabilityTolerance = 0.05
    /// The share of readings that a trimmed mean keeps, in percent: the draft's trimmed mean percentage (TMP).
    static let trimmedMeanPercentage = 95
    /// The most connections that carry load at once: the draft's MNP.
    static let maxConnections = 16
    /// The most steps a direction runs, when its speed does not become stable first. The draft leaves the time limit to
    /// the tool (draft 5.4); spec 3.1 sets about 20 seconds for each direction.
    static let maxSteps = 20

    /// The number of small requests that measure the ping before any load.
    static let pingCount = 20
    /// The least time from the start of one ping while the line is busy to the start of the next.
    static let busyPingInterval = Duration.milliseconds(100)

    /// The size of a connection's first upload body: 16 KiB, which is also the smallest body.
    static let smallestUploadBody = 16 * 1024
    /// The largest upload body: 20 MiB. Servers set up as LibreSpeed and OpenSpeedTest document refuse a longer one.
    static let largestUploadBody = 20 * 1024 * 1024
    /// The time an upload request is sized to take, beside the ping, in seconds.
    static let uploadBodyTime = 0.25
    /// The most bytes of an answer that should be small: a ping, a timing request's 1-byte file, a server's settings
    /// file. A longer one is a wrong answer.
    static let largestSmallAnswer = 64 * 1024

    /// The number of timing requests on new connections before any load, which give the idle delay. Apple's tool makes
    /// as many.
    static let idleRequestCount = 8
    /// The most timing requests a second: the draft's MPS. A pair is two of them, so pairs start at most every 20 ms.
    static let maxTimingRequestsPerSecond = 100
    /// The share of the newest average speed that the timing requests may use: the draft's PTC.
    static let timingShare = 0.05
    /// The bytes the draft counts for a timing request on a new connection, with its TCP and TLS handshakes (draft 5.3).
    static let newConnectionRequestBytes = 5000
    /// The bytes the draft counts for a timing request on a connection that carries the load (draft 5.3).
    static let loadConnectionRequestBytes = 1000
}
