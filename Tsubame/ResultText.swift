import SwiftUI
import TsubameEngine

/// The groups of numbers on a result's page, in the order they appear.
enum MetricGroup: CaseIterable {
    case download
    case upload
    case idle

    var title: LocalizedStringResource {
        switch self {
        case .download:
            LocalizedStringResource("Download", comment: "The heading, on a result's page, of the numbers measured while the test downloads.")
        case .upload:
            LocalizedStringResource("Upload", comment: "The heading, on a result's page, of the numbers measured while the test uploads.")
        case .idle:
            LocalizedStringResource("Idle", comment: "The heading, on a result's page, of the numbers measured before the test loads the connection.")
        }
    }

    /// The group's main numbers, in the engine's order. The times behind a
    /// number are on that number's page instead.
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

    /// The times that the number combines (issue 24), which its page shows.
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
            LocalizedStringResource("Ping", comment: "A number on a result's page, under Idle: the time a small request takes before the connection is loaded.")
        case .jitter:
            LocalizedStringResource("Jitter", comment: "A number on a result's page, under Idle: how much the ping varies from one request to the next.")
        case .downloadBusyPing, .uploadBusyPing:
            LocalizedStringResource("Loaded Ping", comment: "A number on a result's page, under Download or Upload: the ping while the test loads the connection.")
        case .downloadResponsiveness, .uploadResponsiveness:
            LocalizedStringResource("Responsiveness", comment: "A number on a result's page, under Download or Upload: how quickly the connection reacts while it is loaded, in round trips per minute.")
        case .downloadTCPHandshake, .uploadTCPHandshake, .idleTCPHandshake:
            LocalizedStringResource("TCP Handshake", comment: "A time behind responsiveness or idle delay: the time a new connection takes to set up TCP.")
        case .downloadTLSHandshake, .uploadTLSHandshake, .idleTLSHandshake:
            LocalizedStringResource("TLS Handshake per Round Trip", comment: "A time behind responsiveness or idle delay: the time a new connection takes to set up TLS, divided by the number of round trips TLS needs.")
        case .downloadNewConnectionRequest, .uploadNewConnectionRequest, .idleRequest:
            LocalizedStringResource("Request on a New Connection", comment: "A time behind responsiveness or idle delay: the time a small request takes on a connection made for it.")
        case .downloadLoadConnectionRequest, .uploadLoadConnectionRequest:
            LocalizedStringResource("Request on a Loaded Connection", comment: "A time behind responsiveness: the time a small request takes on a connection that carries the test's load.")
        case .idleDelay:
            LocalizedStringResource("Idle Delay", comment: "A number on a result's page, under Idle: the average of the TCP handshake, the TLS handshake and the request on a new connection, before the connection is loaded.")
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

    /// A value of the metric, in its unit, such as "412.3 Mbps".
    func text(_ value: Double) -> Text {
        switch self {
        case .downloadSpeed, .uploadSpeed:
            Text("\(value, format: .number.precision(.fractionLength(1))) Mbps", comment: "A speed in megabits per second, such as 412.3 Mbps.")
        case .downloadResponsiveness, .uploadResponsiveness:
            Text("\(value, format: .number.precision(.fractionLength(0))) RPM", comment: "Responsiveness in round trips per minute, such as 1,250 RPM.")
        case .ping, .jitter, .downloadBusyPing, .uploadBusyPing,
             .downloadTCPHandshake, .downloadTLSHandshake, .downloadNewConnectionRequest, .downloadLoadConnectionRequest,
             .uploadTCPHandshake, .uploadTLSHandshake, .uploadNewConnectionRequest, .uploadLoadConnectionRequest,
             .idleDelay, .idleTCPHandshake, .idleTLSHandshake, .idleRequest:
            Self.millisecondsText(value)
        }
    }

    /// A responsiveness also given as milliseconds: the time of one round trip.
    func millisecondsText(_ value: Double) -> Text? {
        guard self == .downloadResponsiveness || self == .uploadResponsiveness, value > 0 else { return nil }
        return Self.millisecondsText(60_000 / value)
    }

    private static func millisecondsText(_ milliseconds: Double) -> Text {
        Text(
            Measurement(value: milliseconds, unit: UnitDuration.milliseconds),
            format: .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1)))
        )
    }
}

extension Text {
    /// In place of a number that a test measured but that has no value.
    static var noValue: Text {
        Text("No Value", comment: "In place of a number that a test measured but that has no value, in History and on a result's page.")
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
            LocalizedStringResource("Wi-Fi", comment: "The kind of connection a test ran on, in History and on a result's page.")
        case .mobile:
            LocalizedStringResource("Mobile", comment: "The kind of connection a test ran on, mobile data, in History and on a result's page.")
        case .wired:
            LocalizedStringResource("Wired", comment: "The kind of connection a test ran on, a cable such as Ethernet, in History and on a result's page.")
        }
    }
}

/// The two tests (spec 3.1).
enum TestKind {
    case responsiveness
    case classic

    var name: LocalizedStringResource {
        switch self {
        case .responsiveness:
            LocalizedStringResource("Responsiveness", comment: "The name of Apple's Responsiveness test, on a result's page.")
        case .classic:
            LocalizedStringResource("Classic", comment: "The name of the classic download and upload test, on a result's page.")
        }
    }
}

extension TestResult {
    /// The times behind a number that the result holds.
    func times(behind metric: Metric) -> [Metric] {
        metric.times.filter { metrics[$0] != nil }
    }

    /// The test that ran, which the result's numbers tell: a classic result
    /// holds a ping.
    var test: TestKind {
        metrics[.ping] != nil ? .classic : .responsiveness
    }

    /// Whether the classic test ran against a server in Apple's format. It
    /// does when the server does not offer HTTP/2, so responsiveness was not
    /// measured (issue 24).
    var isClassicInPlaceOfResponsiveness: Bool {
        guard test == .classic else { return false }
        switch server.kind {
        case .apple, .appleFormat:
            return true
        case .libreSpeed, .openSpeedTest, .anyAddress:
            return false
        }
    }
}

extension Server {
    /// A short name for the server: Apple, or the host of its address.
    var shortName: String {
        switch kind {
        case .apple:
            String(localized: "Apple", comment: "Apple's servers, as the server of a result in History and on a result's page.")
        case .appleFormat(let address), .libreSpeed(let address), .openSpeedTest(let address), .anyAddress(let address, _):
            address.host(percentEncoded: false) ?? address.absoluteString
        }
    }

    /// The kind of server, as the spec's list of servers names it (spec 3.2).
    var kindName: LocalizedStringResource {
        switch kind {
        case .apple:
            LocalizedStringResource("Apple's servers", comment: "A kind of server, on the page of a result's server: the servers Apple runs for its test.")
        case .appleFormat:
            LocalizedStringResource("Own server in Apple's format", comment: "A kind of server, on the page of a result's server: a server the user runs that speaks Apple's format.")
        case .libreSpeed:
            LocalizedStringResource("LibreSpeed", comment: "A kind of server, on the page of a result's server: a LibreSpeed server. A product name.")
        case .openSpeedTest:
            LocalizedStringResource("OpenSpeedTest", comment: "A kind of server, on the page of a result's server: an OpenSpeedTest server. A product name.")
        case .anyAddress:
            LocalizedStringResource("Any address", comment: "A kind of server, on the page of a result's server: a server given by a download address and an upload address.")
        }
    }

    /// The addresses the user gave for the server, each with its label.
    var addresses: [(label: LocalizedStringResource, address: URL)] {
        switch kind {
        case .apple:
            []
        case .appleFormat(let settings):
            [(LocalizedStringResource("Settings Address", comment: "On the page of a result's server: the address of the settings file of a server in Apple's format."), settings)]
        case .libreSpeed(let address), .openSpeedTest(let address):
            [(LocalizedStringResource("Address", comment: "On the page of a result's server: the address of the server."), address)]
        case .anyAddress(let download, let upload):
            [(LocalizedStringResource("Download Address", comment: "On the page of a result's server: the address the test downloads from."), download),
             (LocalizedStringResource("Upload Address", comment: "On the page of a result's server: the address the test uploads to."), upload)]
        }
    }
}
