import Testing
@testable import TsubameEngine

// The rules of the numbers, with answers worked out by hand from issue 23 and the draft
// (`draft-ietf-ippm-responsiveness`, sections 5.3.1, 5.4 and 5.4.1), on each side of each boundary.

struct SpeedTests {
    /// The body bytes that each load connection has moved by the end of steps 1 to 5, one more connection each step.
    let moved: [[Int64]] = [
        [1_000_000],
        [3_000_000, 1_000_000],
        [5_000_000, 3_000_000, 2_000_000],
        [7_000_000, 5_000_000, 4_000_000, 2_000_000],
        [9_000_000, 7_000_000, 6_000_000, 4_000_000, 2_000_000],
    ]

    @Test func averagesTheLast4StepsOver4Seconds() {
        // The totals are 1, 4, 10, 18 and 28 MB, and each average is its last 4 steps' bytes, times 8 bits, over
        // 4 seconds, in the first 3 steps too: 1 MB over 4 s is 2 Mbit/s. At step 5 the bytes of step 1 leave the
        // average: 27 MB over 4 s is 54 Mbit/s.
        var speed = Speed()
        let averages = moved.enumerated().map { speed.addStep(moved: $1, at: Double($0 + 1)).value }
        #expect(averages == [2, 8, 20, 36, 54])
    }

    @Test func aSteadyRateIsStableFromStep7() {
        // One connection moving 1,000,000 bytes each second averages 2, 4, 6 and then 8 Mbit/s. At step 6 the last
        // 4 averages are 6, 8, 8 and 8: a standard deviation of 0.87, more than 5% of 8. At step 7 they are all 8.
        var speed = Speed()
        var stable: [Bool] = []
        for step in 1...7 {
            _ = speed.addStep(moved: [Int64(step) * 1_000_000], at: Double(step))
            stable.append(speed.isStable)
        }
        #expect(stable == [false, false, false, false, false, false, true])
        #expect(speed.result.value == 8)
        #expect(speed.result.confidence == .high)
    }

    @Test func aSpeedThatIsNotStableAfter20StepsIsOfMediumConfidence() {
        // A connection whose bytes grow as the square of the step: from step 4 the average is 16 × step − 32, so
        // at step 20 the last 4 are 240, 256, 272 and 288, with a standard deviation of 17.9, more than 5% of 288.
        var speed = Speed()
        for step in 1...20 {
            _ = speed.addStep(moved: [Int64(step * step) * 1_000_000], at: Double(step))
        }
        #expect(speed.result.value == 288)
        #expect(!speed.isStable)
        #expect(speed.result.confidence == .medium)
    }

    @Test func aDirectionThatMovedNoBytesHasNoSpeed() {
        // One more connection each step, up to 16, and none of them moves a byte: the test then fails, rather than
        // give a speed of zero.
        var speed = Speed()
        for step in 1...20 {
            _ = speed.addStep(moved: Array(repeating: 0, count: min(step, 16)), at: Double(step))
        }
        #expect(speed.result.value == nil)
    }
}

struct UploadBodyTests {
    // Worked by hand from the rule: a body's request takes a quarter of a second plus the ping, at the rate at which
    // the last request sent its body; at most twice the last body; between 16 KiB and 20 MiB.
    let kib = 1024

    @Test func aRequestTakesAQuarterOfASecondPlusThePing() {
        // 64 KiB sent in half a second, with no ping: a quarter of a second at that rate is 32 KiB.
        #expect(nextUploadBodySize(after: 64 * kib, sent: 65_536, took: .milliseconds(500), ping: .zero) == 32 * kib)
        // 64 KiB sent in 0.2 s: 80 KiB, which is less than twice 64 KiB.
        #expect(nextUploadBodySize(after: 64 * kib, sent: 65_536, took: .milliseconds(200), ping: .zero) == 80 * kib)
        // With a ping of 300 ms, a request of 550 ms is a quarter of a second plus the ping: the same size again.
        #expect(
            nextUploadBodySize(after: 64 * kib, sent: 65_536, took: .milliseconds(550), ping: .milliseconds(300))
                == 64 * kib
        )
    }

    @Test func theRateIsWhatTheRequestSent() {
        // A 64 KiB body of which 32 KiB went in a quarter of a second: 32 KiB.
        #expect(nextUploadBodySize(after: 64 * kib, sent: 32_768, took: .milliseconds(250), ping: .zero) == 32 * kib)
        // A request that sent nothing, as when a server answers before the body starts: the smallest body.
        #expect(nextUploadBodySize(after: 64 * kib, sent: 0, took: .milliseconds(5), ping: .zero) == 16 * kib)
    }

    @Test func aBodyAtMostDoubles() {
        // 64 KiB sent in 0.05 s: 320 KiB at that rate, and twice 64 KiB is 128 KiB.
        #expect(nextUploadBodySize(after: 64 * kib, sent: 65_536, took: .milliseconds(50), ping: .zero) == 128 * kib)
    }

    @Test func aBodyStaysBetween16KiBAnd20MiB() {
        // 16 KiB sent in a second: 4 KiB at that rate, raised to 16 KiB.
        #expect(nextUploadBodySize(after: 16 * kib, sent: 16_384, took: .seconds(1), ping: .zero) == 16 * kib)
        // 16 MiB sent in 0.125 s: 32 MiB at that rate and twice the last, held to 20 MiB.
        #expect(
            nextUploadBodySize(after: 16 * 1024 * kib, sent: 16_777_216, took: .milliseconds(125), ping: .zero)
                == 20 * 1024 * kib
        )
    }
}

struct StabilityTests {
    @Test func stableWhenTheLast4AveragesVaryByLessThan5PercentOfTheNewest() {
        // A mean of 95 and a standard deviation of 4.8, dividing by 4, against 5% of 99.8, which is 4.99.
        #expect(isStable([90.2, 99.8, 90.2, 99.8]))
        // A standard deviation of 5.2 against 5% of 100.2, which is 5.01.
        #expect(!isStable([89.8, 100.2, 89.8, 100.2]))
        // A standard deviation of 5, exactly 5% of 100, is not less than it.
        #expect(!isStable([90, 100, 90, 100]))
    }

    @Test func onlyTheLast4AveragesCount() {
        #expect(isStable([10, 100, 100, 100, 100]))
        #expect(!isStable([100, 100, 100, 100, 10]))
        #expect(!isStable([100, 100, 100]))
    }

    @Test func averagesOfZeroAreNeverStable() {
        #expect(!isStable([0, 0, 0, 0]))
    }

    @Test func howSure() {
        #expect(Confidence(stable: true, steps: 7) == .high)
        #expect(Confidence(stable: false, steps: 4) == .medium)
        #expect(Confidence(stable: false, steps: 3) == .low)
    }
}

struct ReadingTests {
    @Test func theSlowest5PercentAreDropped() {
        // Of 20 readings the slowest is dropped; of 19, none.
        #expect(trimmedMean(of: readings(Array(repeating: 10, count: 19) + [30])) == 10)
        #expect(trimmedMean(of: readings(Array(repeating: 10, count: 18) + [29])) == 11)
        // Of 40 readings the slowest 2 are dropped; of 39, the slowest 1.
        #expect(trimmedMean(of: readings(Array(repeating: 10, count: 38) + [50, 50])) == 10)
        #expect(trimmedMean(of: readings(Array(repeating: 10, count: 37) + [48, 48])) == 11)
        // The slowest wherever it comes in the order.
        #expect(trimmedMean(of: readings([30] + Array(repeating: 10, count: 19))) == 10)
        #expect(trimmedMean(of: []) == nil)
    }

    @Test func jitterIsTheMeanDifferenceFromOneReadingToTheNext() {
        // Differences of 2, 3 and 6, without their signs.
        #expect(jitter(of: readings([10, 12, 9, 15])) == 11.0 / 3)
        // In the order the readings were taken: 10, 20, 30, 40 differ by 10 each, and 10, 30, 20, 40 by 20, 10, 20.
        #expect(jitter(of: readings([10, 20, 30, 40])) == 10)
        #expect(jitter(of: readings([10, 30, 20, 40])) == 50.0 / 3)
        #expect(jitter(of: readings([10])) == nil)
    }

    @Test func busyPingTakesTheReadingsOfTheLast4SecondsOfTheDirection() {
        // A direction that ended at 30 s. A reading belongs to the second in which it finished, so the one at 26 s
        // belongs to the second before the last 4, and the one after 30 s to none of them.
        let busyPings = [
            Reading(time: 25.9, value: 100),
            Reading(time: 26.0, value: 100),
            Reading(time: 26.1, value: 20),
            Reading(time: 30.0, value: 30),
            Reading(time: 30.1, value: 100),
        ]
        #expect(trimmedMean(of: lastSteps(of: busyPings, upTo: 30)) == 25)
    }

    /// Readings one second apart, with these values.
    private func readings(_ values: [Double]) -> [Reading] {
        values.enumerated().map { Reading(time: Double($0 + 1), value: $1) }
    }
}
