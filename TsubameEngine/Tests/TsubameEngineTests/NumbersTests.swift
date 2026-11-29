import Testing
@testable import TsubameEngine

// The answers here are worked out by hand from issues 23 and 24 and the IETF draft, not from the code.

@Suite struct SpeedTests {
    /// 1,000,000 bytes in the first step are 8,000,000 bits; the draft divides them by the whole 4 seconds even in the
    /// first step, so the first average is 2 Mbit/s, not 8.
    @Test func firstStepIsDividedByTheWholeWindow() {
        #expect(Numbers.averageSpeed(bytesPerStep: [1_000_000]) == 2)
    }

    /// Only the newest 4 steps count: 1 + 2 + 3 + 4 million bytes are 80 million bits, over 4 seconds 20 Mbit/s.
    @Test func olderStepsLeaveTheWindow() {
        let bytes: [Int64] = [50_000_000, 1_000_000, 2_000_000, 3_000_000, 4_000_000]
        #expect(Numbers.averageSpeed(bytesPerStep: bytes) == 20)
    }

    /// A steady 100 Mbit/s line moves 12,500,000 bytes a step. The averages climb 25, 50, 75, 100, and the 4 newest
    /// are first equal at step 7: before that their spread is far above 5%. So the speed becomes stable at step 7, at
    /// 100 Mbit/s, with high confidence, and never during the climb.
    @Test func steadyLineBecomesStableAtStepSeven() {
        var bytes: [Int64] = []
        var averages: [Double] = []
        var stableAt: Int?
        for step in 1...20 where stableAt == nil {
            bytes.append(12_500_000)
            averages.append(Numbers.averageSpeed(bytesPerStep: bytes))
            if Numbers.isStable(averages) { stableAt = step }
        }
        #expect(averages.prefix(4) == [25, 50, 75, 100])
        #expect(stableAt == 7)
        #expect(averages.last == 100)
        #expect(Numbers.confidence(isStable: true, steps: 7) == .high)
    }

    /// Every byte arrived in the first step, 1,000,000 of them, and then nothing: the first four averages are all
    /// 2 Mbit/s, but three of them cover only part of their window, so the speed is not stable.
    @Test func stallAfterTheFirstStepIsNotStable() {
        var bytes: [Int64] = [1_000_000]
        var averages = [Numbers.averageSpeed(bytesPerStep: bytes)]
        for _ in 2...4 {
            bytes.append(0)
            averages.append(Numbers.averageSpeed(bytesPerStep: bytes))
        }
        #expect(averages == [2, 2, 2, 2])
        #expect(!Numbers.isStable(averages))
    }

    /// An endless upload counted 1,250,000 bytes in each of its first 7 steps, then nothing for 4 steps, as on the
    /// 2 Mbit/s bench line (issue 46). The averages climb 2.5, 5, 7.5, 10 and are 10 Mbit/s from step 4, so the speed is
    /// stable at step 7. After step 11 the newest average is 0, but the average since 4 seconds before stability covers
    /// steps 4 to 11: 5,000,000 bytes in 8 seconds, 5 Mbit/s. Starting one step early would give 6,250,000 bytes in 9
    /// seconds, 5.56. In step 7 itself it is that step's average, 10.
    @Test func speedSinceStabilityKeepsItsFourSecondsBefore() {
        let bytes: [Int64] = Array(repeating: 1_250_000, count: 7) + Array(repeating: 0, count: 4)
        let averages = (1...bytes.count).map { Numbers.averageSpeed(bytesPerStep: Array(bytes.prefix($0))) }
        #expect(!Numbers.isStable(Array(averages.prefix(6))))
        #expect(Numbers.isStable(Array(averages.prefix(7))))
        #expect(averages.last == 0)
        #expect(Numbers.averageSpeed(bytesPerStep: bytes, sinceStable: 7) == 5)
        #expect(Numbers.averageSpeed(bytesPerStep: Array(bytes.prefix(7)), sinceStable: 7) == 10)
    }

    /// The newest four averages are 90, 100, 110, 120: their mean is 105 and their standard deviation √125 ≈ 11.2, far
    /// above 5% of 120 (6).
    @Test func climbingSpeedIsNotStable() {
        #expect(!Numbers.isStable([30, 60, 90, 90, 100, 110, 120]))
    }

    /// No bytes are no speed to be stable at.
    @Test func zeroIsNotStable() {
        #expect(!Numbers.isStable(Array(repeating: 0, count: 7)))
    }

    /// Draft 5.4.1: medium when at least 4 steps ran without stability, low with fewer.
    @Test func confidenceWithoutStability() {
        #expect(Numbers.confidence(isStable: false, steps: 20) == .medium)
        #expect(Numbers.confidence(isStable: false, steps: 4) == .medium)
        #expect(Numbers.confidence(isStable: false, steps: 3) == .low)
    }
}

@Suite struct PingTests {
    /// Of 20 readings the slowest one is dropped, wherever it stands: 19 readings of 10 ms and one of 200 ms give 10.
    @Test func slowestOfTwentyIsDropped() {
        let readings = [200] + Array(repeating: 10.0, count: 19)
        #expect(Numbers.trimmedMean(readings) == 10)
    }

    /// Of 19 readings none is dropped: 1 to 19 ms give 10.
    @Test func noneOfNineteenIsDropped() {
        #expect(Numbers.trimmedMean((1...19).map(Double.init)) == 10)
    }

    /// Of 40 readings the slowest 2 are dropped: 1 to 38 ms remain, whose mean is 19.5.
    @Test func slowestTwoOfFortyAreDropped() {
        #expect(Numbers.trimmedMean((1...40).reversed().map(Double.init)) == 19.5)
    }

    @Test func noReadingsHaveNoMean() {
        #expect(Numbers.trimmedMean([]) == nil)
    }

    /// 10, 12, 9, 9, 15: the differences in order are 2, 3, 0 and 6, whose mean is 2.75. Sorted readings would give
    /// 1.5, and differences with their sign 1.25.
    @Test func jitterFollowsTheReadingsInOrder() {
        #expect(Numbers.jitter([10, 12, 9, 9, 15]) == 2.75)
    }

    @Test func oneReadingHasNoJitter() {
        #expect(Numbers.jitter([10]) == nil)
    }

    /// A direction began at 10 s and ended after 7 steps, at 17 s. Its last 4 steps run from 13 s, exclusive, to 17 s:
    /// the readings at 13.5, 15 and 17 s count, and their mean is 30. The reading at 13 s finished in step 3, and the
    /// one after 17 s finished after the direction ended.
    @Test func busyPingTakesTheLastFourSteps() {
        let stepEnds: [Double] = [10, 11, 12, 13, 14, 15, 16, 17]
        let readings = [
            Reading(time: 11.5, value: 1000),
            Reading(time: 13, value: 1000),
            Reading(time: 13.5, value: 20),
            Reading(time: 15, value: 30),
            Reading(time: 17, value: 40),
            Reading(time: 17.01, value: 1000),
        ]
        #expect(Numbers.trimmedMean(readings, inLastStepsOf: stepEnds) == 30)
    }

    /// A direction of 4 steps keeps all its readings.
    @Test func busyPingOfFourStepsTakesThemAll() {
        let readings = [Reading(time: 10.2, value: 20), Reading(time: 13.9, value: 40)]
        #expect(Numbers.trimmedMean(readings, inLastStepsOf: [10, 11, 12, 13, 14]) == 30)
    }

    @Test func busyPingWithoutReadingsHasNoValue() {
        #expect(Numbers.trimmedMean([], inLastStepsOf: [10, 11, 12, 13, 14]) == nil)
    }
}

@Suite struct ResponsivenessTests {
    /// A direction began at 10 s and ran 7 steps: the last 4 run from 13 s, exclusive, to 17 s. In them the TCP
    /// handshakes are 19 of 10 ms and one of 400 ms, whose slowest is dropped: 10. The TLS handshakes give 20, the
    /// requests on new connections 30, and the requests on load connections 50 and 70, so 60. Readings at 12 and 13 s
    /// finished before the window, and one at 17.5 s after it.
    ///
    /// The delay on new connections is (10 + 20 + 30) / 3 = 20 ms, on load connections 60 ms. Their mean is 40 ms,
    /// so the responsiveness is 60000 / 40 = 1500 round trips a minute. The draft's mean of two RPM figures,
    /// (3000 + 1000) / 2, would give 2000.
    @Test func responsivenessCombinesTheLastFourSteps() {
        let stepEnds: [Double] = [10, 11, 12, 13, 14, 15, 16, 17]
        let early = Reading(time: 12, value: 1000)
        let timings = Timings(
            tcp: [early] + Array(repeating: Reading(time: 14, value: 10), count: 19) + [Reading(time: 16, value: 400)],
            tls: [early, Reading(time: 13.1, value: 20), Reading(time: 17, value: 20)],
            newRequest: [Reading(time: 13, value: 1000), Reading(time: 15, value: 30), Reading(time: 17.5, value: 1000)],
            loadRequest: [early, Reading(time: 14, value: 50), Reading(time: 16.9, value: 70)]
        )
        let delays = Numbers.delays(timings, stepEnds: stepEnds)
        #expect(delays == Delays(tcp: 10, tls: 20, newRequest: 30, loadRequest: 60))
        #expect(Numbers.responsiveness(delays) == 1500)
    }

    /// A time of zero is left out of the delay on new connections, as Apple's tool does. Behind a relay that answers
    /// the TCP handshake itself, Apple's tool logged these trimmed means: TCP 0.000, TLS 92.621, request on new
    /// connections 89.517 and request on load connections 303.174, and from them a delay on new connections of 91.069
    /// and a responsiveness of 304.381.
    ///
    /// By hand: (92.621 + 89.517) / 2 = 91.069 ms, and 60000 / ((91.069 + 303.174) / 2) = 304.381 round trips a
    /// minute, to the log's three decimals. Dividing by three would give 60.713 ms and 329.77.
    @Test func zeroTimeIsLeftOutOfTheDelayOnNewConnections() throws {
        let delays = Delays(tcp: 0, tls: 92.621, newRequest: 89.517, loadRequest: 303.174)
        let newConnection = try #require(
            Numbers.newConnectionDelay(tcp: delays.tcp, tls: delays.tls, request: delays.newRequest)
        )
        #expect(abs(newConnection - 91.069) < 0.0005)
        #expect(abs(try #require(Numbers.responsiveness(delays)) - 304.381) < 0.0005)
    }

    /// A handshake under 1 ms is left out too: URLSession gives handshakes in whole milliseconds, so it says only that
    /// most read 0. Behind the same relay the engine measured a TCP handshake of 0.06, a TLS handshake of 72.70 and a
    /// request of 70.12, where Apple's tool read the TCP handshake as 0: (72.70 + 70.12) / 2 = 71.41 ms, not
    /// (0.06 + 72.70 + 70.12) / 3 = 47.63. A request is timed to the microsecond and is kept under 1 ms: directly on
    /// the loopback, TCP 0.13, TLS 2.25 and request 0.22 give (2.25 + 0.22) / 2 = 1.235 ms.
    @Test func handshakeUnderOneMillisecondIsLeftOut() throws {
        let behindRelay = try #require(Numbers.newConnectionDelay(tcp: 0.06, tls: 72.70, request: 70.12))
        #expect(abs(behindRelay - 71.41) < 1e-9)
        let loopback = try #require(Numbers.newConnectionDelay(tcp: 0.13, tls: 2.25, request: 0.22))
        #expect(abs(loopback - 1.235) < 1e-9)
    }

    /// With both handshakes under 1 ms and a request of zero there is no time that was measured, and no delay: not
    /// 0 ms, nor a division of nothing by nothing.
    @Test func nothingMeasuredGivesNoDelayOnNewConnections() {
        #expect(Numbers.newConnectionDelay(tcp: 0.5, tls: 0.75, request: 0) == nil)
        #expect(Numbers.responsiveness(Delays(tcp: 0, tls: 0, newRequest: 0, loadRequest: 50)) == nil)
    }

    /// Without a request on a load connection in the last steps there is no responsiveness, not one from new
    /// connections alone.
    @Test func setWithoutReadingGivesNoResponsiveness() {
        #expect(Numbers.responsiveness(Delays(tcp: 10, tls: 20, newRequest: 30, loadRequest: nil)) == nil)
    }

    /// The last four results are 1000, 1010, 990 and 1000: their standard deviation is √50 ≈ 7.1, below 5% of 1000
    /// (50), so the responsiveness is stable. Spread as 800, 1000, 1200, 1000 it is √20000 ≈ 141, above 50.
    @Test func responsivenessStableWhenTheLastFourVaryLittle() {
        #expect(Numbers.responsivenessIsStable([nil, 1000, 1010, 990, 1000]))
        #expect(!Numbers.responsivenessIsStable([800, 1000, 1200, 1000]))
    }

    /// A second without a result is not stable, and three results are too few.
    @Test func responsivenessNotStableWithAGapOrTooFewResults() {
        #expect(!Numbers.responsivenessIsStable([1000, 1000, nil, 1000]))
        #expect(!Numbers.responsivenessIsStable([1000, 1000, 1000]))
    }

    /// Draft 5.4.1, counting the steps from the one in which the speed became stable, that one included: from step 7
    /// to step 10 are 4 steps, medium; from 17 to 20 also 4, medium; from 18 to 20 only 3, low. A speed that never
    /// became stable leaves no step, low; a responsiveness that became stable is high.
    @Test func responsivenessConfidence() {
        #expect(Numbers.responsivenessConfidence(isStable: true, speedStableAt: 7, steps: 10) == .high)
        #expect(Numbers.responsivenessConfidence(isStable: false, speedStableAt: 7, steps: 10) == .medium)
        #expect(Numbers.responsivenessConfidence(isStable: false, speedStableAt: 17, steps: 20) == .medium)
        #expect(Numbers.responsivenessConfidence(isStable: false, speedStableAt: 18, steps: 20) == .low)
        #expect(Numbers.responsivenessConfidence(isStable: false, speedStableAt: nil, steps: 20) == .low)
    }

    /// A pair counts 5,000 + 1,000 bytes, 48,000 bits. At 10 Mbit/s, 5% is 500,000 bit/s, so a pair takes 96 ms of it;
    /// at 1 Mbit/s 960 ms. At 48 Mbit/s it is 20 ms, the draft's 100 timing requests a second, and faster lines keep
    /// to that limit.
    @Test func pairIntervalKeepsThePairsWithinFivePercent() {
        let expected: [(speed: Double, interval: Duration)] = [
            (10, .milliseconds(96)), (1, .milliseconds(960)), (48, .milliseconds(20)), (1000, .milliseconds(20)),
        ]
        for (speed, interval) in expected {
            let worked = Numbers.pairInterval(averageSpeed: speed)!
            #expect(abs((worked - interval) / .seconds(1)) < 1e-6, "\(speed) Mbit/s")
        }
    }

    /// No pair fits within 5% of nothing.
    @Test func noPairsAtZeroSpeed() {
        #expect(Numbers.pairInterval(averageSpeed: 0) == nil)
    }
}
