import Foundation
import Testing
import TsubameEngine
@testable import Tsubame

/// How a speed is written, everywhere in the app (issue 61).
@MainActor
struct SpeedTextTests {
    /// The rule: one decimal, two significant digits below 1 Mbps, and no
    /// decimal from 1,000 Mbps. The last part looks at the number as it is
    /// shown, so 999.96, which one decimal would round to 1,000.0, is written
    /// 1,000. Each text here is worked out by hand from the rule.
    @Test(arguments: [
        (0.123, "0.12"),
        (7.84, "7.8"),
        (412.34, "412.3"),
        (999.94, "999.9"),
        (999.96, "1,000"),
        (1000, "1,000"),
        (1234.56, "1,235"),
    ])
    func speedIsWrittenByItsRule(speed: Double, text: String) {
        let format = Metric.speedFormat(speed).locale(Locale(identifier: "en_US"))
        #expect(speed.formatted(format) == text)
    }
}
