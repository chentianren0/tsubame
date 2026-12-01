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

    /// The metric's unit, as the axis of a chart of its readings names it.
    var unit: LocalizedStringResource {
        switch self {
        case .downloadSpeed, .uploadSpeed:
            LocalizedStringResource("Mbps", comment: "The unit of a speed, megabits per second, beside the axis of a chart.")
        case .downloadResponsiveness, .uploadResponsiveness:
            LocalizedStringResource("RPM", comment: "The unit of responsiveness, round trips per minute, beside the axis of a chart.")
        case .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleDelay, .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            LocalizedStringResource("ms", comment: "The unit of a time, milliseconds, beside the axis of a chart.")
        }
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
        return text(value, spoken: false).accessibilityLabel(text(value, spoken: true))
    }

    /// A value of the metric as VoiceOver reads it, with the unit in words,
    /// such as "412.3 megabits per second": for a view that gives VoiceOver
    /// its own value.
    func spokenText(_ value: Double?) -> Text {
        guard let value else { return .noValue }
        return text(value, spoken: true)
    }

    private func text(_ value: Double, spoken: Bool) -> Text {
        switch self {
        case .downloadSpeed, .uploadSpeed:
            let number = Self.speedFormat(value)
            return spoken
                ? Text("\(value, format: number) megabits per second", comment: "A speed as VoiceOver reads it, such as 412.3 megabits per second.")
                : Text("\(value, format: number) Mbps", comment: "A speed in megabits per second, such as 412.3 Mbps.")
        case .downloadResponsiveness, .uploadResponsiveness:
            let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0))
            return spoken
                ? Text("\(value, format: number) round trips per minute", comment: "Responsiveness as VoiceOver reads it, such as 1,250 round trips per minute.")
                : Text("\(value, format: number) RPM", comment: "Responsiveness in round trips per minute, such as 1,250 RPM.")
        case .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleDelay, .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            let measurement = Measurement(value: value, unit: UnitDuration.milliseconds)
            let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))
            return Text(measurement, format: .measurement(width: spoken ? .wide : .abbreviated, usage: .asProvided, numberFormatStyle: number))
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

    /// A responsiveness as the time of one round trip, in milliseconds.
    func roundTripText(_ value: Double?) -> Text? {
        guard self == .downloadResponsiveness || self == .uploadResponsiveness, let value, value > 0 else { return nil }
        return Metric.idleRequest.text(60_000 / value)
    }
}

private extension Text {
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
    /// does when the server does not offer HTTP/2 (issue 24), so that
    /// responsiveness was not measured. A classic result holds a ping.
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
