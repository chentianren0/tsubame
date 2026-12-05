import SwiftUI
import TsubameEngine

/// A result in History as a glance (issue 71), in the instrument's language:
/// the two speeds, each after its direction's arrow in the direction's colour,
/// and one unit after them. Below, in the secondary colour, the time, the
/// server's short name and the kind of connection; the day is the heading
/// above the row. A speed without a value is a dash.
///
/// The digits have one width, and each speed keeps the width of the widest
/// usual one, so that the speeds and the units of the rows line up. Where the
/// row is too narrow for both speeds on one line, as at the large text sizes,
/// the upload goes under the download, and the second line wraps.
///
/// It reads only what `StoredResult` keeps for the list, never the result with
/// its readings. To VoiceOver it is one element. A failed test has a glance of
/// its own (`FailureGlance`).
struct ResultGlance: View {
    let result: StoredResult

    /// The sizes of a speed and of the unit, which follow the text size:
    /// History is read.
    @ScaledMetric(relativeTo: .title2) private var numberSize: CGFloat = 24
    @ScaledMetric(relativeTo: .subheadline) private var unitSize: CGFloat = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Self.gap) {
                    speed(.download)
                    speed(.upload)
                    unit
                }
                VStack(alignment: .leading, spacing: 0) {
                    speed(.download)
                    HStack(alignment: .firstTextBaseline, spacing: Self.gap) {
                        speed(.upload)
                        unit
                    }
                }
            }
            GlanceDetails(date: result.date, server: result.server, connection: result.connection)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private func speed(_ direction: TestDirection) -> some View {
        GlanceSpeed(direction: direction, value: value(of: direction), font: .readoutNumber(size: numberSize, weight: Self.weight))
    }

    private var unit: some View {
        Text(Metric.downloadSpeed.unit)
            .font(.readoutUnit(size: unitSize))
            .foregroundStyle(.secondary)
    }

    private func value(of direction: TestDirection) -> Double? {
        switch direction {
        case .download: result.downloadSpeed
        case .upload: result.uploadSpeed
        }
    }

    /// What VoiceOver reads: each speed after its direction, with its unit in
    /// words, then the time, the server and the connection.
    private var spoken: Text {
        let speeds = [TestDirection.download, .upload].map { direction in
            Measured.named(Text(direction.title), direction.speed.spokenText(value(of: direction)))
        }
        let time = GlanceDetails.time(result.date)
        let server = Text(result.server.shortName)
        guard let connection = result.connection else {
            return Text("\(speeds[0]), \(speeds[1]), \(time), \(server)", comment: "What VoiceOver reads of a result in History, without a kind of connection: both speeds after their directions, the time and the server's short name, such as Download 412.3 megabits per second, Upload 38.0 megabits per second, 21:04, Apple.")
        }
        return Text("\(speeds[0]), \(speeds[1]), \(time), \(server), \(Text(connection.name))", comment: "What VoiceOver reads of a result in History: both speeds after their directions, the time, the server's short name and the kind of connection, such as Download 412.3 megabits per second, Upload 38.0 megabits per second, 21:04, Apple, Wi-Fi.")
    }

    /// The space between the two speeds, and before the unit.
    private static let gap: CGFloat = 12
    /// The weight of a speed: that of the instrument's numbers at rest.
    private static let weight: CGFloat = 0.3
}

/// A failed test in History as a glance (issue 90), quieter than a result's:
/// where a result's speeds would be, the title that the Test screen gave the
/// failure, after a symbol of its own, in the secondary colour, and in the
/// text's own colour on a chosen row's highlight, where the secondary would
/// fade into it. Below, as for a result, the time, the server's short name
/// and the kind of connection. It has no number, and shows none.
///
/// To VoiceOver it is one element, which says first that the test failed:
/// some titles, such as Unexpected Answer, don't.
struct FailureGlance: View {
    let failure: StoredFailure

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: Self.symbol)
                    .font(.subheadline.weight(.semibold))
                Text(failure.reason.title(for: failure.server))
            }
            .foregroundStyle(OnHighlight(HierarchicalShapeStyle.secondary))
            GlanceDetails(date: failure.date, server: failure.server, connection: failure.connection)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// What VoiceOver reads: that the test failed and why, then the time, the
    /// server and the connection.
    private var spoken: Text {
        let reason = Text(failure.reason.title(for: failure.server))
        let time = GlanceDetails.time(failure.date)
        let server = Text(failure.server.shortName)
        guard let connection = failure.connection else {
            return Text("Failed Test, \(reason), \(time), \(server)", comment: "What VoiceOver reads of a failed test in History, without a kind of connection: why it failed, the time and the server's short name, such as Failed Test, Couldn't Reach the Server, 21:04, nas.local.")
        }
        return Text("Failed Test, \(reason), \(time), \(server), \(Text(connection.name))", comment: "What VoiceOver reads of a failed test in History: why it failed, the time, the server's short name and the kind of connection, such as Failed Test, Couldn't Reach the Server, 21:04, Apple, Wi-Fi.")
    }
}

extension FailureGlance {
    /// The symbol of a failed test, before its reason in its row and on its
    /// page, and before Show Failed Tests in History's menu.
    static let symbol = "exclamationmark.circle"
}

/// The line below a glance, in the secondary colour: the time of the test, the
/// server's short name and the kind of connection.
private struct GlanceDetails: View {
    let date: Date
    let server: Server
    let connection: ConnectionKind?

    var body: some View {
        Text.dotted(.dotted(Self.time(date), Text(server.shortName)), connection.map { Text($0.name) })
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    /// The time of a test, as the device writes it: in 12 or 24 hours.
    static func time(_ date: Date) -> Text {
        Text(date, format: .dateTime.hour().minute())
    }
}

/// One speed of a glance: its direction's arrow, then the number, at the
/// trailing end of the width of the widest usual speed.
private struct GlanceSpeed: View {
    let direction: TestDirection
    let value: Double?
    let font: Font

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: direction.symbol)
                .font(.subheadline.weight(.semibold))
                .imageScale(.small)
                .foregroundStyle(OnHighlight(direction.color))
            ZStack(alignment: .trailing) {
                // Four digits with a decimal, such as 888.8: what most speeds
                // take. A speed of 1,000 Mbps or more has no decimal.
                Text(verbatim: "888.8")
                    .hidden()
                number
            }
            .font(font)
        }
    }

    private var number: Text {
        guard let value else {
            return Text(verbatim: "—").foregroundStyle(.secondary)
        }
        return Text(value, format: Metric.speedFormat(value))
    }
}

/// A style of a glance, or the text's own colour on a prominent background,
/// such as a chosen row's highlight on iPad and the Mac: a direction's colour,
/// whose blue is the highlight's, or the secondary colour of a failed test's
/// reason, which fades into it.
private nonisolated struct OnHighlight<Style: ShapeStyle>: ShapeStyle {
    let style: Style

    init(_ style: Style) {
        self.style = style
    }

    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        environment.backgroundProminence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(style)
    }
}
