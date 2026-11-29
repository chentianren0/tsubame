import Testing
@testable import TsubameEngine

// The answers here are worked out by hand from issue 23 and the IETF draft, not from the code.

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
    /// 2 Mbit/s, but three of them cover only part of their window, so the speed is not stable. At step 5 the newest
    /// window holds steps 2 to 5, which counted nothing: the line went quiet.
    @Test func stallAfterTheFirstStepIsNotStableButQuiet() {
        var bytes: [Int64] = [1_000_000]
        var averages = [Numbers.averageSpeed(bytesPerStep: bytes)]
        for _ in 2...4 {
            bytes.append(0)
            averages.append(Numbers.averageSpeed(bytesPerStep: bytes))
        }
        #expect(averages == [2, 2, 2, 2])
        #expect(!Numbers.isStable(averages))
        #expect(!Numbers.isQuiet(bytesPerStep: bytes))
        bytes.append(0)
        #expect(Numbers.isQuiet(bytesPerStep: bytes))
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

    /// Three silent steps at the start are too early to tell. One body of 16 KiB in the newest 4 steps keeps a slow
    /// line alive.
    @Test func quietNeedsAWholeSilentWindow() {
        #expect(!Numbers.isQuiet(bytesPerStep: [0, 0, 0]))
        #expect(Numbers.isQuiet(bytesPerStep: [0, 0, 0, 0]))
        #expect(!Numbers.isQuiet(bytesPerStep: [0, 16_384, 0, 0, 0]))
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
        #expect(Numbers.busyPing(readings, stepEnds: stepEnds) == 30)
    }

    /// A direction of 4 steps keeps all its readings.
    @Test func busyPingOfFourStepsTakesThemAll() {
        let readings = [Reading(time: 10.2, value: 20), Reading(time: 13.9, value: 40)]
        #expect(Numbers.busyPing(readings, stepEnds: [10, 11, 12, 13, 14]) == 30)
    }

    @Test func busyPingWithoutReadingsHasNoValue() {
        #expect(Numbers.busyPing([], stepEnds: [10, 11, 12, 13, 14]) == nil)
    }
}
