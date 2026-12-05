import SwiftUI
import TsubameEngine

/// The groups of a result's numbers, in order.
enum MetricGroup: CaseIterable {
    case download
    case upload
    case idle

    var title: LocalizedStringResource {
        switch self {
        case .download:
            LocalizedStringResource("Download", comment: "The download direction of a test: the label of its readout on the Test screen, what VoiceOver says when the download begins, and the heading of its numbers in a result.")
        case .upload:
            LocalizedStringResource("Upload", comment: "The upload direction of a test: the label of its readout on the Test screen, what VoiceOver says when the upload begins, and the heading of its numbers in a result.")
        case .idle:
            LocalizedStringResource("Idle", comment: "The heading, on a result's page, of the numbers measured before the test loads the connection.")
        }
    }

    /// The group's main numbers, in the engine's order. The times behind a
    /// number are shown with that number instead.
    var metrics: [Metric] {
        Metric.allCases.filter { $0.group == self && !$0.isTime }
    }
}

extension MetricGroup {
    /// The direction of the group, or nil for the idle numbers, which belong
    /// to none.
    var direction: TestDirection? {
        switch self {
        case .download: .download
        case .upload: .upload
        case .idle: nil
        }
    }
}

extension Metric {
    /// The group the metric belongs to.
    var group: MetricGroup {
        switch self {
        case .downloadSpeed, .downloadBusyPing, .downloadResponsiveness, .downloadTCPHandshake,
             .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest:
            .download
        case .uploadSpeed, .uploadBusyPing, .uploadResponsiveness, .uploadTCPHandshake,
             .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest:
            .upload
        case .ping, .jitter, .idleDelay, .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            .idle
        }
    }

    /// The times that the number combines (issue 24), shown with it.
    var times: [Metric] {
        switch self {
        case .downloadResponsiveness:
            [.downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest]
        case .uploadResponsiveness:
            [.uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest]
        case .idleDelay:
            [.idleTCPHandshake, .idleTLSHandshake, .idleRequest]
        case .downloadSpeed, .uploadSpeed, .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            []
        }
    }

    /// Whether the metric is a time behind another number, rather than one of
    /// a test's main numbers (spec 3.1).
    var isTime: Bool {
        Metric.allCases.contains { $0.times.contains(self) }
    }

    /// The metric's name, under its group's heading.
    var name: LocalizedStringResource {
        switch self {
        case .downloadSpeed, .uploadSpeed:
            LocalizedStringResource("Speed", comment: "A number on a result's page, under Download or Upload: the speed, in megabits per second.")
        case .ping:
            LocalizedStringResource("Ping", comment: "The name of a number of a result, measured before the connection is loaded: the time a small request takes. On the Test screen it stands before the number, as in Ping 12.1 ms.")
        case .jitter:
            LocalizedStringResource("Jitter", comment: "The name of a number of a result, measured before the connection is loaded: how much the ping varies from one request to the next. On the Test screen it stands before the number, as in Jitter 0.8 ms.")
        case .downloadBusyPing, .uploadBusyPing:
            LocalizedStringResource("Loaded Ping", comment: "The name of a number of a result, for download or for upload: the ping while the test loads the connection. On the Test screen it stands before the number below a readout, as in Loaded Ping 23.4 ms.")
        case .downloadResponsiveness, .uploadResponsiveness:
            LocalizedStringResource("Responsiveness", comment: "The name of a number of a result, for download or for upload: how quickly the connection reacts while it is loaded, in round trips per minute. On the Test screen it stands before the number below a readout, as in Responsiveness 1,250 RPM.")
        case .downloadTCPHandshake, .uploadTCPHandshake, .idleTCPHandshake:
            LocalizedStringResource("TCP Handshake", comment: "A time behind responsiveness or idle delay: the time a new connection takes to set up TCP.")
        case .downloadTLSHandshake, .uploadTLSHandshake, .idleTLSHandshake:
            LocalizedStringResource("TLS Handshake per Round Trip", comment: "A time behind responsiveness or idle delay: the time a new connection takes to set up TLS, divided by the number of round trips TLS needs.")
        case .downloadNewConnectionRequest, .uploadNewConnectionRequest, .idleRequest:
            LocalizedStringResource("Request on a New Connection", comment: "A time behind responsiveness or idle delay: the time a small request takes on a connection made for it.")
        case .downloadLoadConnectionRequest, .uploadLoadConnectionRequest:
            LocalizedStringResource("Request on a Loaded Connection", comment: "A time behind responsiveness: the time a small request takes on a connection that carries the test's load.")
        case .idleDelay:
            LocalizedStringResource("Idle Delay", comment: "The name of a number of a result, measured before the connection is loaded: the average of the TCP handshake, the TLS handshake and the request on a new connection. On the Test screen it stands before the number, as in Idle Delay 14.0 ms.")
        }
    }

    /// The metric's unit, as the axis of a chart of its readings names it. A
    /// row of History has the unit of a speed once, after both speeds.
    var unit: LocalizedStringResource {
        switch self {
        case .downloadSpeed, .uploadSpeed:
            LocalizedStringResource("Mbps", comment: "The unit of a speed, megabits per second, beside the axis of a chart, and after the two speeds of a result in History, as in ↓ 412.3 ↑ 38.0 Mbps.")
        case .downloadResponsiveness, .uploadResponsiveness:
            LocalizedStringResource("RPM", comment: "The unit of responsiveness, round trips per minute, beside the axis of a chart.")
        case .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleDelay, .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            LocalizedStringResource("ms", comment: "The unit of a time, milliseconds, beside the axis of a chart.")
        }
    }

    /// One plain sentence on the number, for a reader who is not a network
    /// engineer: what it measured and whether more or less is better. A time
    /// behind another number says what it measured.
    var sentence: LocalizedStringResource {
        switch self {
        case .downloadSpeed:
            LocalizedStringResource("How fast this device received data from the server. More is better.", comment: "The sentence on the download speed, at the top of its evidence: for a reader who is not a network engineer.")
        case .uploadSpeed:
            LocalizedStringResource("How fast this device sent data to the server. More is better.", comment: "The sentence on the upload speed, at the top of its evidence: for a reader who is not a network engineer.")
        case .downloadResponsiveness:
            LocalizedStringResource("How quickly the connection answered while it was busy downloading, in round trips a minute. More is better.", comment: "The sentence on the responsiveness while downloading, at the top of its evidence: for a reader who is not a network engineer. A round trip is a request to the server and its answer.")
        case .uploadResponsiveness:
            LocalizedStringResource("How quickly the connection answered while it was busy uploading, in round trips a minute. More is better.", comment: "The sentence on the responsiveness while uploading, at the top of its evidence: for a reader who is not a network engineer. A round trip is a request to the server and its answer.")
        case .downloadBusyPing:
            LocalizedStringResource("How long a small request took to reach the server and come back while the connection was busy downloading. Less is better.", comment: "The sentence on the loaded ping while downloading, at the top of its evidence: for a reader who is not a network engineer.")
        case .uploadBusyPing:
            LocalizedStringResource("How long a small request took to reach the server and come back while the connection was busy uploading. Less is better.", comment: "The sentence on the loaded ping while uploading, at the top of its evidence: for a reader who is not a network engineer.")
        case .ping:
            LocalizedStringResource("How long a small request took to reach the server and come back while the connection was quiet. Less is better.", comment: "The sentence on the ping, measured before the test loads the connection, at the top of its evidence: for a reader who is not a network engineer.")
        case .jitter:
            LocalizedStringResource("How much the ping changed from one request to the next. Less is better.", comment: "The sentence on the jitter, at the top of its evidence: for a reader who is not a network engineer.")
        case .idleDelay:
            LocalizedStringResource("How long it took to reach the server and get an answer while the connection was quiet. Less is better.", comment: "The sentence on the idle delay, measured before the test loads the connection, at the top of its evidence: for a reader who is not a network engineer.")
        case .downloadTCPHandshake, .uploadTCPHandshake, .idleTCPHandshake:
            LocalizedStringResource("The time a new connection to the server took to open.", comment: "The sentence on the TCP handshake, a time behind responsiveness or idle delay, in the evidence: for a reader who is not a network engineer.")
        case .downloadTLSHandshake, .uploadTLSHandshake, .idleTLSHandshake:
            LocalizedStringResource("The time a new connection took to become secure, divided by the round trips that took.", comment: "The sentence on the TLS handshake per round trip, a time behind responsiveness or idle delay, in the evidence: for a reader who is not a network engineer.")
        case .downloadNewConnectionRequest, .uploadNewConnectionRequest, .idleRequest:
            LocalizedStringResource("The time a small request took on a connection opened for it.", comment: "The sentence on the request on a new connection, a time behind responsiveness or idle delay, in the evidence: for a reader who is not a network engineer.")
        case .downloadLoadConnectionRequest, .uploadLoadConnectionRequest:
            LocalizedStringResource("The time a small request took on a connection that was carrying the test's data.", comment: "The sentence on the request on a loaded connection, a time behind responsiveness, in the evidence: for a reader who is not a network engineer.")
        }
    }

    /// Whether the metric's readings are a series, one for each step of the
    /// test, which a chart joins: a speed's average each second, and a
    /// responsiveness's result each second. The readings of the others are
    /// single timing requests, which a chart marks and does not join.
    var readingsAreSeries: Bool {
        switch self {
        case .downloadSpeed, .uploadSpeed, .downloadResponsiveness, .uploadResponsiveness:
            true
        case .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleDelay, .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            false
        }
    }

    /// The colour of the metric's data: its direction's, or none for a
    /// number measured before the test loads the connection.
    var color: Color {
        group.direction?.color ?? .secondary
    }

    /// Whether the metric is a responsiveness, in round trips per minute.
    var isResponsiveness: Bool {
        self == .downloadResponsiveness || self == .uploadResponsiveness
    }

    /// Whether the metric is a speed, which leads its direction.
    var isSpeed: Bool {
        self == .downloadSpeed || self == .uploadSpeed
    }

    /// A value of the metric in its unit, such as "412.3 Mbps", or "No Value"
    /// for a number that was measured but has no value. VoiceOver reads the
    /// unit in words.
    func text(_ value: Double?) -> Text {
        guard let value else { return .noValue }
        return text(value, spoken: false, numberFont: nil).accessibilityLabel(text(value, spoken: true, numberFont: nil))
    }

    /// A value of the metric in its unit, as a readout sets it: the number in
    /// a font of its own and in the primary style, the unit in the font and
    /// the style of the text around it. One text, so that a translation can
    /// reorder the two.
    func text(_ value: Double, numberFont: Font) -> Text {
        text(value, spoken: false, numberFont: numberFont).accessibilityLabel(text(value, spoken: true, numberFont: nil))
    }

    /// A reading of the metric in its list. The system times a handshake in
    /// whole milliseconds, so a handshake's reading has no decimal it does not
    /// have, and one of 0 was shorter than 1 ms. A TLS handshake per round
    /// trip is half a whole millisecond where TLS took two round trips.
    func readingText(_ value: Double) -> Text {
        guard isHandshake else { return text(value) }
        return readingText(value, spoken: false).accessibilityLabel(readingText(value, spoken: true))
    }

    /// A reading of the metric as VoiceOver reads it, with the unit in words.
    func spokenReadingText(_ value: Double) -> Text {
        isHandshake ? readingText(value, spoken: true) : spokenText(value)
    }

    private func readingText(_ value: Double, spoken: Bool) -> Text {
        let width: Measurement<UnitDuration>.FormatStyle.UnitWidth = spoken ? .wide : .abbreviated
        guard value > 0 else {
            let one = Text(Measurement(value: 1, unit: UnitDuration.milliseconds), format: .measurement(width: width))
            return Text("Under \(one)", comment: "A reading of a TCP or TLS handshake that was shorter than 1 ms, which the system times in whole milliseconds: in its list, and as VoiceOver reads it. The placeholder is 1 ms, or 1 millisecond in words.")
        }
        return Text(Measurement(value: value, unit: UnitDuration.milliseconds), format: .measurement(width: width, usage: .asProvided, numberFormatStyle: readingNumberFormat(value)))
    }

    /// The range of the metric's readings, from the lowest to the highest, as
    /// their list writes them but with the unit once, such as "22 to 81 ms",
    /// or one value where they are all the same.
    func rangeText(_ range: ClosedRange<Double>) -> Text {
        let high = readingText(range.upperBound)
        guard range.lowerBound < range.upperBound else { return high }
        if isHandshake, range.lowerBound <= 0 {
            return Text("under \(Text(1, format: .number)) to \(high)", comment: "The range of the readings of a TCP or TLS handshake whose shortest was under 1 ms, which the system times in whole milliseconds, below its chart in the evidence, as in 8 readings · under 1 to 3 ms. The first placeholder is the number 1, without its unit, the second the longest reading with its unit.")
        }
        return Self.range(Text(range.lowerBound, format: readingNumberFormat(range.lowerBound)), high)
    }

    /// The range of the metric's readings as VoiceOver reads it, each value
    /// with its unit in words.
    func spokenRangeText(_ range: ClosedRange<Double>) -> Text {
        let high = spokenReadingText(range.upperBound)
        guard range.lowerBound < range.upperBound else { return high }
        return Self.range(spokenReadingText(range.lowerBound), high)
    }

    private static func range(_ low: Text, _ high: Text) -> Text {
        Text("\(low) to \(high)", comment: "The range of a number's readings, from the lowest to the highest, below its chart in the evidence, as in 494 readings · 22 to 81 ms. The first placeholder is the lowest value without its unit, the second the highest with its unit. As VoiceOver reads it, both have their unit, in words.")
    }

    /// How the number of a value is written, without its unit: a speed as
    /// `speedFormat` says, a responsiveness in whole round trips, a time to a
    /// tenth of a millisecond.
    private func numberFormat(_ value: Double) -> FloatingPointFormatStyle<Double> {
        if isSpeed {
            Self.speedFormat(value)
        } else if isResponsiveness {
            .number.precision(.fractionLength(0))
        } else {
            .number.precision(.fractionLength(1))
        }
    }

    /// How the number of a reading is written: as the metric's value, but a
    /// handshake's with no decimal it does not have.
    private func readingNumberFormat(_ value: Double) -> FloatingPointFormatStyle<Double> {
        isHandshake ? .number.precision(.fractionLength(0...1)) : numberFormat(value)
    }

    /// Whether the metric is a TCP or a TLS handshake.
    var isHandshake: Bool {
        switch self {
        case .downloadTCPHandshake, .downloadTLSHandshake, .uploadTCPHandshake, .uploadTLSHandshake,
             .idleTCPHandshake, .idleTLSHandshake:
            true
        case .downloadSpeed, .uploadSpeed, .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadResponsiveness, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadResponsiveness, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleDelay, .idleRequest:
            false
        }
    }

    /// A value of the metric as VoiceOver reads it, with the unit in words,
    /// such as "412.3 megabits per second": for a view that gives VoiceOver
    /// its own value.
    func spokenText(_ value: Double?) -> Text {
        guard let value else { return .noValue }
        return text(value, spoken: true, numberFont: nil)
    }

    private func text(_ value: Double, spoken: Bool, numberFont: Font?) -> Text {
        /// The number alone, in its own font where it has one.
        func number(_ format: FloatingPointFormatStyle<Double>) -> Text {
            guard let numberFont else { return Text(value, format: format) }
            return Text(value, format: format).font(numberFont).foregroundStyle(.primary)
        }
        switch self {
        case .downloadSpeed, .uploadSpeed:
            let number = number(numberFormat(value))
            return spoken
                ? Text("\(number) megabits per second", comment: "A speed as VoiceOver reads it, such as 412.3 megabits per second.")
                : Text("\(number) Mbps", comment: "A speed in megabits per second, such as 412.3 Mbps.")
        case .downloadResponsiveness, .uploadResponsiveness:
            let number = number(numberFormat(value))
            return spoken
                ? Text("\(number) round trips per minute", comment: "Responsiveness as VoiceOver reads it, such as 1,250 round trips per minute.")
                : Text("\(number) RPM", comment: "Responsiveness in round trips per minute, such as 1,250 RPM.")
        case .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleDelay, .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            let measurement = Measurement(value: value, unit: UnitDuration.milliseconds)
            let style = Measurement<UnitDuration>.FormatStyle(width: spoken ? .wide : .abbreviated, usage: .asProvided, numberFormatStyle: numberFormat(value))
            guard let numberFont else { return Text(measurement, format: style) }
            // The system writes the unit of a time, in each language. The
            // parts of its text say which is the number.
            var parts = measurement.formatted(style.attributed)
            for run in parts.runs where run.measurement == .value {
                parts[run.range].font = numberFont
                parts[run.range].foregroundColor = .primary
            }
            return Text(parts)
        }
    }

    /// How a speed in megabits per second is written, everywhere in the app:
    /// with one decimal; with two significant digits below 1 Mbps, so that a
    /// very slow line does not read 0.0; and with no decimal from 1,000 Mbps,
    /// so that a speed never needs more than five digits. The last rule looks
    /// at the number as it is shown: 999.96 reads 1,000, not 1,000.0.
    static func speedFormat(_ value: Double) -> FloatingPointFormatStyle<Double> {
        if value < 1 {
            .number.precision(.significantDigits(1...2))
        } else if value < 999.95 {
            .number.precision(.fractionLength(1))
        } else {
            .number.precision(.fractionLength(0))
        }
    }

    /// A responsiveness as the time of one round trip, in milliseconds: a
    /// minute divided by the round trips in it. Nil for another number.
    func roundTrip(_ value: Double?) -> Double? {
        guard isResponsiveness, let value, value > 0 else { return nil }
        return 60_000 / value
    }

    /// A responsiveness as the time of one round trip, such as "52.0 ms".
    func roundTripText(_ value: Double?) -> Text? {
        roundTrip(value).map { Metric.idleRequest.text($0) }
    }
}

extension Text {
    /// In place of a number that a test measured but that has no value.
    static var noValue: Text {
        Text("No Value", comment: "In place of a number that a test measured but that has no value, on the Test screen and in a result.")
    }
}

extension Confidence {
    var name: LocalizedStringResource {
        switch self {
        case .low:
            LocalizedStringResource("Low", comment: "How sure a speed or a responsiveness is, on its page: the measurement neither settled nor ran long enough.")
        case .medium:
            LocalizedStringResource("Medium", comment: "How sure a speed or a responsiveness is, on its page: the measurement ran long enough but did not settle.")
        case .high:
            LocalizedStringResource("High", comment: "How sure a speed or a responsiveness is, on its page: the measurement settled.")
        }
    }
}

extension ConnectionKind {
    var name: LocalizedStringResource {
        switch self {
        case .wifi:
            LocalizedStringResource("Wi-Fi", comment: "The kind of connection, in the status line on the Test screen, as in Apple · Wi-Fi, and in a result.")
        case .mobile:
            LocalizedStringResource("Mobile", comment: "The kind of connection, mobile data, in the status line on the Test screen, as in Apple · Mobile, and in a result.")
        case .wired:
            LocalizedStringResource("Wired", comment: "The kind of connection, a cable such as Ethernet, in the status line on the Test screen, as in Apple · Wired, and in a result.")
        }
    }
}

extension TestResult {
    /// The times behind a number that the result holds.
    func times(behind metric: Metric) -> [Metric] {
        metric.times.filter { metrics[$0] != nil }
    }

    /// The data the test moved in a speed's direction, with its name, shown
    /// with the speed.
    func data(of metric: Metric) -> (name: LocalizedStringResource, bytes: Int64)? {
        switch metric {
        case .downloadSpeed:
            (LocalizedStringResource("Downloaded", comment: "A row on the page of the download speed: the data the test received."), bytesReceived)
        case .uploadSpeed:
            (LocalizedStringResource("Uploaded", comment: "A row on the page of the upload speed: the data the test sent."), bytesSent)
        default:
            nil
        }
    }

    /// Whether the classic test ran against a server in Apple's format, as it
    /// does when the connection to the server does not use HTTP/2 (issue 24),
    /// so that responsiveness was not measured. A classic result holds a ping.
    var isClassicInPlaceOfResponsiveness: Bool {
        guard metrics[.ping] != nil else { return false }
        switch server.kind {
        case .apple, .appleFormat:
            return true
        case .libreSpeed, .openSpeedTest, .anyAddress:
            return false
        }
    }
}
