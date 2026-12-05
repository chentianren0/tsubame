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
/// its readings. To VoiceOver it is one element.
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
            Text.dotted(.dotted(time, Text(result.server.shortName)), result.connection.map { Text($0.name) })
                .font(.subheadline)
                .foregroundStyle(.secondary)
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

    /// The time of the test, as the device writes it: in 12 or 24 hours.
    private var time: Text {
        Text(result.date, format: .dateTime.hour().minute())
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
                .foregroundStyle(DirectionStyle(color: direction.color))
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

/// A direction's colour, or the system's monochrome style on a prominent
/// background, such as a chosen row on the Mac, whose highlight is the
/// download's blue.
private nonisolated struct DirectionStyle: ShapeStyle {
    let color: Color

    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        environment.backgroundProminence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(color)
    }
}
