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

    /// The time of one round trip shown beside a responsiveness is a minute
    /// divided by the responsiveness, which counts round trips in a minute
    /// (the draft's RPM). Combined as Apple's tool does, it is then the mean
    /// of the delay on a new connection and the request on a loaded one, so
    /// it agrees with the times shown under it. Worked out by hand from the
    /// four times of the sample of Apple's test: download, the new connection
    /// (38.016 + 39.700 + 45.924) / 3 = 41.213 ms, then (41.213 + 70.529) / 2
    /// = 55.87 ms; upload, (168.076 + 170.618 + 186.568) / 3 = 175.087 ms,
    /// then (175.087 + 275.216) / 2 = 225.15 ms.
    @Test func roundTripAgreesWithTheTimesBehindIt() throws {
        let apple = try #require(samples.first { $0.server == .apple && $0.metrics[.idleDelay] != nil })
        let download = try #require(Metric.downloadResponsiveness.roundTrip(apple.metrics[.downloadResponsiveness]?.value))
        let upload = try #require(Metric.uploadResponsiveness.roundTrip(apple.metrics[.uploadResponsiveness]?.value))
        #expect(abs(download - 55.87) < 0.01)
        #expect(abs(upload - 225.15) < 0.01)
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
