import Foundation
import Testing
import TsubameEngine
@testable import Tsubame

/// What a result's page shows (issue 68), on the sample results.
@MainActor
struct ResultPageTests {
    let samples = try! ResultsExport.samples().results.map(\.test)

    /// Every main number that a result holds is on its page, in its group,
    /// also one that has no value; a time behind a number is not one of
    /// them. The lists come from the issue: a direction shows its speed and
    /// its responsiveness after Apple's test, or its loaded ping after a
    /// classic one; the idle numbers are the idle delay, or the ping and the
    /// jitter. A number left out would not be missed by a reader.
    @Test func pageShowsEveryMainNumberOfTheResult() throws {
        let apple = try #require(samples.first { $0.server == .apple && $0.metrics[.idleDelay] != nil })
        #expect(apple.mainMetrics(of: .download) == [.downloadSpeed, .downloadResponsiveness])
        #expect(apple.mainMetrics(of: .upload) == [.uploadSpeed, .uploadResponsiveness])
        #expect(apple.mainMetrics(of: .idle) == [.idleDelay])

        let classic = try #require(samples.first { $0.server == .apple && $0.metrics[.ping] != nil })
        #expect(classic.mainMetrics(of: .download) == [.downloadSpeed, .downloadBusyPing])
        #expect(classic.mainMetrics(of: .upload) == [.uploadSpeed, .uploadBusyPing])
        #expect(classic.mainMetrics(of: .idle) == [.ping, .jitter])

        // The sample on a server given by two addresses measured an upload
        // loaded ping without a value: its page reads No Value there.
        let anyAddress = try #require(samples.first { if case .anyAddress = $0.server.kind { true } else { false } })
        #expect(anyAddress.metrics[.uploadBusyPing]?.value == nil)
        #expect(anyAddress.mainMetrics(of: .upload) == [.uploadSpeed, .uploadBusyPing])
    }

    /// Responsiveness counts round trips in a minute (the draft's RPM), so
    /// one round trip takes a minute divided by it. Worked out by hand for
    /// the sample of Apple's test: 60,000 ms / 1,153.28 = 52.03 ms, and
    /// 60,000 ms / 280.35 = 214.02 ms.
    @Test func roundTripIsAMinuteDividedByTheResponsiveness() {
        #expect(abs(Metric.downloadResponsiveness.roundTrip(1153.2814279164204)! - 52.03) < 0.01)
        #expect(abs(Metric.uploadResponsiveness.roundTrip(280.34821910468577)! - 214.02) < 0.01)
        #expect(Metric.downloadBusyPing.roundTrip(61.1) == nil)
    }

    /// The data used is what the test sent and received together, written as
    /// the system writes a file's size, in powers of 1,000. Worked out by hand
    /// for the sample of Apple's test: 95,225,051 + 532,952,532 bytes =
    /// 628,177,583 bytes, 628.2 MB. The data received alone would read
    /// 533.0 MB, and powers of 1,024 would read 599.1 MB.
    @Test func dataUsedIsWhatTheTestSentAndReceived() throws {
        let apple = try #require(samples.first { $0.server == .apple && $0.metrics[.idleDelay] != nil })
        #expect(apple.dataUsed == 628_177_583)
        #expect(apple.dataUsed.formatted(.byteCount(style: .file).locale(Locale(identifier: "en_US"))) == "628.2 MB")
    }
}
